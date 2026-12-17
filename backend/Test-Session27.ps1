param([int]$Port = 18097)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session27_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session27-check'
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
    $ram=Request POST '/parts' 201 @{code='RAM27';name='RAM 8GB';unit='thanh'} $tokens.admin
    $pid27=$ram.id
    $null=Request POST "/parts/$pid27/receipts" 201 @{quantity=5;unitPrice=350000} $tokens.admin
    $ticket=Request POST '/tickets' 201 @{assetId='30000000-0000-0000-0000-000000000010';description='Replace RAM';priority='NORMAL'} $tokens.user
    $tid=$ticket.id
    $null=Request PUT "/tickets/$tid/assignment" 204 @{assigneeId=$users.tech.id;version=0} $tokens.admin
    $body=@{requestId=[guid]::NewGuid().ToString();partId=$pid27;quantity=1;note='Replace faulty RAM'}
    $null=Request POST "/tickets/$tid/parts" 409 $body $tokens.tech
    $null=Request POST "/tickets/$tid/start" 204 @{version=1} $tokens.tech
    $null=Request POST "/tickets/$tid/parts" 403 $body $tokens.other
    $null=Request POST "/tickets/$tid/parts" 403 $body $tokens.user
    $null=Request POST "/tickets/$tid/parts" 400 @{requestId=[guid]::NewGuid().ToString();partId=$pid27;quantity=0} $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$pid27';") -eq '5') 'Wrong state rights and quantity leave stock unchanged'
    $result=Request POST "/tickets/$tid/parts" 201 $body $tokens.tech
    Check ($result.remainingStock -eq 4 -and (Query "SELECT stock FROM maintenance.parts WHERE id='$pid27';") -eq '4') 'Issue one from five leaves four'
    Check ((Query "SELECT count(*) FROM maintenance.part_replacements r JOIN maintenance.stock_movements m ON m.id=r.movement_id WHERE r.ticket_id='$tid' AND m.movement_type='OUT' AND m.quantity=1 AND m.unit_price=350000 AND m.actor_id='$($users.tech.id)' AND m.occurred_at IS NOT NULL;") -eq '1') 'Movement and replacement recorded with actor time and price'
    $null=Request POST "/tickets/$tid/parts" 409 @{requestId=[guid]::NewGuid().ToString();partId=$pid27;quantity=6} $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$pid27';") -eq '4' -and (Query "SELECT count(*) FROM maintenance.stock_movements WHERE movement_type='OUT';") -eq '1' -and (Query "SELECT count(*) FROM maintenance.part_replacements;") -eq '1') 'Insufficient stock changes neither stock nor movement nor replacement'
    $body.requestId=[guid]::NewGuid().ToString()
    $null=Query "ALTER TABLE maintenance.part_replacements ADD CONSTRAINT test_fail CHECK(false) NOT VALID;"
    $null=Request POST "/tickets/$tid/parts" 400 $body $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$pid27';") -eq '4' -and (Query "SELECT count(*) FROM maintenance.stock_movements WHERE movement_type='OUT';") -eq '1') 'Failure writing replacement rolls back stock and movement'
    $null=Query "ALTER TABLE maintenance.part_replacements DROP CONSTRAINT test_fail;"
    $history=@(Request GET "/tickets/$tid/parts" 200 $null $tokens.user)
    $null=Request GET "/tickets/$tid/parts" 403 $null $tokens.other
    Check ($history.Count -eq 1 -and $history[0].quantity -eq 1) 'Reporter sees replacement history and outsider is rejected'
    $null=Request POST "/tickets/$tid/restore" 204 @{version=2;resolution='Replaced RAM and tested'} $tokens.tech
    $null=Request POST "/tickets/$tid/parts" 409 $body $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$pid27';") -eq '4') 'Restored ticket cannot consume more stock'
    Write-Output "SUCCESS: $checks session27 checks passed."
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
