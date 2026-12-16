param([int]$Port = 18096)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session26_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session26-check'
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


    $password='S24-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-24@example.com";password=$password;fullName="Session24 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $ram=Request POST '/parts' 201 @{code='RAM-TEST';name='RAM 8GB';unit='thanh'} $tokens.admin
    $ssd=Request POST '/parts' 201 @{code='SSD-TEST';name='SSD 256GB';unit='cai'} $tokens.admin
    Check ($ram.id -and $ssd.id) 'ADMIN creates RAM and SSD'
    $null=Request POST '/parts' 409 @{code='ram-test';name='Duplicate';unit='thanh'} $tokens.admin
    $null=Request POST '/parts' 403 @{code='OTHER';name='Other';unit='cai'} $tokens.tech
    $null=Request GET '/parts' 403 $null $tokens.user
    Check $true 'Duplicate code and unauthorized access rejected'
    $id=$ram.id
    $receipt=Request POST "/parts/$id/receipts" 201 @{quantity=5;unitPrice=350000;note='Sample RAM lot'} $tokens.admin
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$id';") -eq '5') 'Receive five RAM increases stock to five'
    $history=@(Request GET "/parts/$id/movements" 200 $null $tokens.tech)
    Check ($history.Count -eq 1 -and $history[0].actor_id -eq $users.admin.id -and $history[0].quantity -eq 5 -and $history[0].unit_price -eq 350000 -and $history[0].occurred_at) 'Receipt preserves price quantity actor and time'
    $null=Request POST "/parts/$id/receipts" 400 @{quantity=0;unitPrice=1} $tokens.admin
    $null=Request POST "/parts/$id/receipts" 400 @{quantity=1;unitPrice=-1} $tokens.admin
    $null=Request POST "/parts/$id/receipts" 403 @{quantity=1;unitPrice=1} $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$id';") -eq '5') 'Rejected inputs leave stock unchanged'
    $null=Request POST "/parts/$id/receipts" 201 @{quantity=2;unitPrice=400000} $tokens.admin
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$id';") -eq '7') 'Second lot accumulates stock'
    Check ((Query "SELECT count(*) FROM maintenance.stock_movements WHERE part_id='$id' AND unit_price=350000;") -eq '1') 'Original lot price remains unchanged'
    $sid=$ssd.id
    $null=Request POST "/parts/$sid/receipts" 201 @{quantity=3;unitPrice=500000} $tokens.admin
    $list=Request GET '/parts' 200 $null $tokens.tech
    Check ($list.totalElements -eq 2 -and ($list.items | Where-Object code -eq 'SSD-TEST').stock -eq 3) 'Inventory lists independent SSD stock'
    Write-Output "SUCCESS: $checks session26 checks passed."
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
