param([int]$Port = 18087)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session17_' + [guid]::NewGuid().ToString('N')
$settings = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $projectDir '.env')) {
    if ($line -match '^(POSTGRES_PASSWORD|POSTGRES_PORT)=(.*)$') { $settings[$Matches[1]] = $Matches[2].Trim() }
}
$dbPort = if ($settings['POSTGRES_PORT']) { $settings['POSTGRES_PORT'] } else { '5432' }
$oldPassword = $env:DB_PASSWORD
$oldUrl = $env:DB_URL
$oldUser = $env:DB_USER
$process = $null
$createdDatabase = $false
$checks = 0
$logDir = Join-Path $PSScriptRoot 'target/session17-check'
New-Item -ItemType Directory -Force $logDir | Out-Null

function Query([string]$sql) {
    $result = & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d $database -v ON_ERROR_STOP=1 -Atc $sql
    if ($LASTEXITCODE -ne 0) { throw 'SQL verification failed.' }
    return ($result -join "`n").Trim()
}
function Check([bool]$condition, [string]$message) {
    if (-not $condition) { throw "FAIL: $message" }
    $script:checks++
    Write-Output "PASS: $message"
}
function Request([string]$method, [string]$path, [int]$expected, $body = $null, [string]$token = "") {
    $arguments = @{ Uri = "http://127.0.0.1:$Port/api$path"; Method = $method; UseBasicParsing = $true; TimeoutSec = 10 }
    if ($token) { $arguments.Headers = @{Authorization="Bearer $token"} }
    if ($null -ne $body) {
        $arguments.ContentType = 'application/json; charset=utf-8'
        $arguments.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json))
    }
    try { $result = Invoke-WebRequest @arguments; $status = [int]$result.StatusCode }
    catch {
        if (-not $_.Exception.Response) { throw }
        $status = [int]$_.Exception.Response.StatusCode
        if ($status -ne $expected) { throw }
        return $null
    }
    if ($status -ne $expected) { throw "Expected $expected, received $status for $method $path" }
    if ($result.Content) { return ($result.Content | ConvertFrom-Json) }
}
try {
    & docker compose --project-directory $projectDir exec -T postgres createdb -U maintenance $database
    if ($LASTEXITCODE -ne 0) { throw 'Cannot create isolated test database.' }
    $createdDatabase = $true
    $env:DB_PASSWORD = $settings['POSTGRES_PASSWORD']
    $env:DB_URL = "jdbc:postgresql://localhost:$dbPort/$database"
    $env:DB_USER = 'maintenance'
    $out = Join-Path $logDir 'backend.log'
    $err = Join-Path $logDir 'backend.err.log'
    $process = Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"' + $jar + '"'), '--spring.profiles.active=dev', "--server.port=$Port") -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $ready = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        if ($process.HasExited) { throw "Backend failed. Read $out and $err" }
        if ((Test-Path $out) -and (Select-String -Path $out -Pattern 'Started EquipmentMaintenanceApplication' -Quiet)) { $ready = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $ready) { throw 'Backend startup timed out.' }
    . (Join-Path $PSScriptRoot 'Test-AuthHelper.ps1')
    $admin = New-TestAdminToken "http://127.0.0.1:$Port" $database $projectDir
    $password = 'Test-' + [guid]::NewGuid().ToString('N')
    $userBody = @{email='user17@example.com';password=$password;fullName='Test USER'}
    $techBody = @{email='tech17@example.com';password=$password;fullName='Test TECH'}
    $user = Request POST '/auth/register' 201 $userBody
    $tech = Request POST '/auth/register' 201 $techBody
    $userId=$user.id;$techId=$tech.id
    $null=Query "UPDATE maintenance.users SET role='TECH' WHERE id='$techId'; UPDATE maintenance.rooms SET manager_id='$techId' WHERE code='LAB-A';"
    $userToken=(Request POST '/auth/login' 200 $userBody).accessToken
    $techToken=(Request POST '/auth/login' 200 $techBody).accessToken
    $pc='30000000-0000-0000-0000-000000000012'
    $outside='30000000-0000-0000-0000-000000000013'
    $payload=@{code='PC-012';name='Authorized change';roomCode='LAB-A';status='ACTIVE';version=0;warrantyEndDate='2030-12-31'}
    $new=@{code='S17-NEW';name='Created by admin';roomCode='LAB-A';status='ACTIVE'}
    $profile=@{vendor='Vendor S17';endDate='2031-01-01'}
    foreach($path in @('/assets','/rooms',"/assets/$pc","/assets/$pc/warranty")) {
        $null=Request GET $path 401
        foreach($token in @($userToken,$techToken,$admin)) { $null=Request GET $path 200 $null $token }
        Check $true "GET $path requires authentication and allows all three roles"
    }
    foreach($token in @($userToken,$techToken)) {
        $null=Request POST '/assets' 403 $new $token
        $null=Request DELETE "/assets/$pc" 403 $null $token
    }
    Check $true 'Only ADMIN may create or soft-delete devices'
    $null=Request PUT "/assets/$pc" 403 $payload $userToken
    $null=Request PUT "/assets/$pc/warranty" 403 $profile $userToken
    Check ((Query "SELECT version FROM maintenance.assets WHERE id='$pc';") -eq '0') 'USER writes return 403 and leave SQL unchanged'
    $saved=Request PUT "/assets/$pc" 200 $payload $admin
    Check ($saved.name -eq 'Authorized change' -and $saved.version -eq 1) 'ADMIN performs the exact same update successfully'
    $payload.version=$saved.version;$payload.name='Assigned TECH update'
    $saved=Request PUT "/assets/$pc" 200 $payload $techToken
    Check ($saved.version -eq 2) 'TECH may edit a device in the assigned room'
    $null=Request PUT "/assets/$pc/warranty" 200 $profile $techToken
    Check ((Request GET "/assets/$pc/warranty" 200 $null $userToken).vendor -eq 'Vendor S17') 'Assigned TECH saves warranty and USER reads it'
    $other=Request GET "/assets/$outside" 200 $null $techToken
    $other.name='Forbidden outside update'
    $null=Request PUT "/assets/$outside" 403 $other $techToken
    $null=Request PUT "/assets/$outside/warranty" 403 $profile $techToken
    Check ((Query "SELECT version FROM maintenance.assets WHERE id='$outside';") -eq '0') 'TECH cannot change another room by swapping asset UUID'
    $payload.version=(Request GET "/assets/$pc" 200 $null $techToken).version
    $payload.roomCode='LAB-B'
    $null=Request PUT "/assets/$pc" 403 $payload $techToken
    Check ((Query "SELECT r.code FROM maintenance.assets a JOIN maintenance.rooms r ON r.id=a.room_id WHERE a.id='$pc';") -eq 'LAB-A') 'TECH cannot move an assigned device to an unassigned room'
    $payload.roomCode='LAB-A'
    $null=Query "UPDATE maintenance.rooms SET manager_id='$userId' WHERE code='LAB-A';"
    $null=Request PUT "/assets/$pc" 403 $payload $techToken
    $null=Request PUT "/assets/$pc" 403 $payload $userToken
    Check $true 'Removing assignment takes effect; USER room manager still cannot write'
    $created=Request POST '/assets' 201 $new $admin
    $createdId=$created.id
    $null=Request PUT "/assets/$createdId/warranty" 200 $profile $admin
    $null=Request DELETE "/assets/$createdId" 204 $null $admin
    $null=Request GET "/assets/$createdId" 404 $null $admin
    Check ((Query "SELECT count(*) FROM maintenance.assets WHERE id='$createdId' AND deleted_at IS NOT NULL;") -eq '1') 'ADMIN create/warranty/delete works and retains soft-deleted row'
    $null=Query "UPDATE maintenance.users SET role='USER' WHERE id='$techId';"
    $null=Request PUT "/assets/$pc/warranty" 403 $profile $techToken
    Check $true 'Demotion takes effect with old TECH token'
    $null=Query "UPDATE maintenance.users SET active=false WHERE id='$userId';"
    $null=Request GET '/assets' 401 $null $userToken
    $null=Request GET '/rooms' 401 $null $userToken
    Check $true 'Disabling user immediately rejects existing token on catalog routes'
    foreach($path in @('/assets','/rooms',"/assets/$pc/warranty")) { $null=Request GET $path 401 $null 'tampered-token' }
    Check $true 'Invalid token rejected on catalog routes'
    $null=Request POST '/assets' 401 $new
    $null=Request PUT "/assets/$pc" 401 $payload
    $null=Request DELETE "/assets/$pc" 401
    $null=Request PUT "/assets/$pc/warranty" 401 $profile
    Check $true 'Anonymous writes consistently return 401'
    Write-Output "SUCCESS: $checks checks passed against isolated PostgreSQL database."
} finally {
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id; $process.WaitForExit() }
    if ($createdDatabase) {
        & docker compose --project-directory $projectDir exec -T postgres dropdb -U maintenance --force $database
        if ($LASTEXITCODE -ne 0) { Write-Warning "Could not remove test database $database" }
    }
    $env:DB_PASSWORD = $oldPassword
    $env:DB_URL = $oldUrl
    $env:DB_USER = $oldUser
}
