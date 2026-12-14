param([int]$Port = 18092)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session22_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session22-check'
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

    $password='S22-'+[guid]::NewGuid().ToString('N')
    $a=@{email='a22@example.com';password=$password;fullName='User A 22'}
    $b=@{email='b22@example.com';password=$password;fullName='User B 22'}
    $userA=Request POST '/auth/register' 201 $a
    $userB=Request POST '/auth/register' 201 $b
    $tokenA=(Request POST '/auth/login' 200 $a).accessToken
    $tokenB=(Request POST '/auth/login' 200 $b).accessToken
    $payload=@{assetId='30000000-0000-0000-0000-000000000010';description='May khong len nguon';priority='HIGH';reporterId=$userB.id}
    $null=Request POST '/tickets' 401 $payload
    $null=Request GET '/tickets/mine' 401
    Check $true 'Anonymous create/list rejected'
    $ticket=Request POST '/tickets' 201 $payload $tokenA
    $id=$ticket.id
    Check ($ticket.reporterId -eq $userA.id -and $ticket.assetId -eq $payload.assetId) 'Reporter comes from JWT, forged reporter ignored'
    Check (([datetime]$ticket.dueAt - [datetime]$ticket.createdAt).TotalHours -eq 4) 'HIGH deadline is 4 hours'
    Check ((Query "SELECT count(*) FROM maintenance.ticket_events WHERE ticket_id='$id' AND actor_id='$($userA.id)' AND event_type='CREATED';") -eq '1') 'Creation event persisted'
    Check ((Query "SELECT status||':'||version FROM maintenance.assets WHERE id='$($payload.assetId)';") -eq 'REPORTED:1') 'Asset becomes REPORTED and edit version advances'
    $null=Request POST '/tickets' 409 $payload $tokenA
    Check ((Query "SELECT count(*) FROM maintenance.tickets WHERE asset_id='$($payload.assetId)';") -eq '1') 'Repeated report rejected without duplicate'
    $mine=Request GET '/tickets/mine' 200 $null $tokenA
    Check ($mine.totalElements -eq 1 -and $mine.items[0].id -eq $id) 'Reporter can reload same ticket ID'
    $other=Request GET "/tickets/mine?reporterId=$($userA.id)" 200 $null $tokenB
    Check ($other.totalElements -eq 0) 'Other user cannot list first user tickets via query override'
    foreach($bad in @(
        @{assetId='30000000-0000-0000-0000-000000000011';description=' ';priority='NORMAL'},
        @{assetId='30000000-0000-0000-0000-000000000011';description='test';priority='URGENT'},
        @{description='test';priority='NORMAL'},
        @{assetId='not-a-uuid';description='test';priority='NORMAL'},
        @{assetId='30000000-0000-0000-0000-000000000011';description=('x'*4001);priority='NORMAL'}
    )) { $null=Request POST '/tickets' 400 $bad $tokenA }
    Check $true 'Blank, oversized, missing, malformed and invalid priority rejected'
    $null=Request POST '/tickets' 404 @{assetId=[guid]::NewGuid().ToString();description='test';priority='NORMAL'} $tokenA
    $null=Query "UPDATE maintenance.assets SET deleted_at=now() WHERE code='PC-014';"
    $null=Request POST '/tickets' 404 @{assetId='30000000-0000-0000-0000-000000000014';description='test';priority='NORMAL'} $tokenA
    Check $true 'Missing and soft-deleted devices rejected'
    $null=Request POST '/tickets' 409 @{assetId='30000000-0000-0000-0000-000000000013';description='test';priority='NORMAL'} $tokenA
    Check $true 'Maintenance device rejected'
    $normal=Request POST '/tickets' 201 @{assetId='30000000-0000-0000-0000-000000000011';description='Fan noise';priority='NORMAL'} $tokenA
    Check (([datetime]$normal.dueAt - [datetime]$normal.createdAt).TotalHours -eq 24) 'NORMAL deadline is 24 hours'
    $p0=Request GET '/tickets/mine?size=1&page=0' 200 $null $tokenA
    $p1=Request GET '/tickets/mine?size=1&page=1' 200 $null $tokenA
    Check ($p0.totalElements -eq 2 -and $p0.items[0].id -ne $p1.items[0].id) 'Pagination contains distinct tickets'
    $null=Request GET '/tickets/mine?size=51' 400 $null $tokenA
    $null=Request GET '/tickets/mine?page=-1' 400 $null $tokenA
    Check $true 'Invalid pagination rejected'
    if ($env:S22_BROWSER_SCRIPT) {
        $env:S22_EMAIL=$a.email; $env:S22_PASSWORD=$password
        & $env:S22_NODE $env:S22_BROWSER_SCRIPT
        if($LASTEXITCODE -ne 0){throw 'Browser test failed'}
        Remove-Item Env:S22_EMAIL,Env:S22_PASSWORD
        Check $true 'Mobile browser report and reload passed'
    }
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
