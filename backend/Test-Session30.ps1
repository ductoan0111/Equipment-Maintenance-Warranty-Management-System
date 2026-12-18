param([int]$Port = 18100)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session30_' + [guid]::NewGuid().ToString('N')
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
$results = [System.Collections.Generic.List[object]]::new()
$logDir = Join-Path $PSScriptRoot 'target/session30-check'
New-Item -ItemType Directory -Force $logDir | Out-Null

function Query([string]$sql) {
    $result = & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d $database -v ON_ERROR_STOP=1 -Atc $sql
    if ($LASTEXITCODE -ne 0) { throw 'SQL verification failed.' }
    return ($result -join "`n").Trim()
}
function Check([bool]$condition, [string]$message) {
    if (-not $condition) { throw "FAIL: $message" }
    $script:checks++
    $script:results.Add(@{name=$message;passed=$true})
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


    $password='S30-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-30@example.com";password=$password;fullName="Session30 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    # Only the isolated fixture database: the seed has PC-012 marked REPORTED.
    $asset=Query "SELECT id FROM maintenance.assets WHERE code='PC-012';"
    $null=Query "UPDATE maintenance.assets SET status='ACTIVE' WHERE id='$asset';"
    $ram=Request POST '/parts' 201 @{code='RAM30';name='RAM acceptance';unit='thanh'} $tokens.admin
    $part=$ram.id
    $null=Request POST "/parts/$part/receipts" 201 @{quantity=5;unitPrice=100000} $tokens.admin
    $before=[int](Query "SELECT stock FROM maintenance.parts WHERE id='$part';")
    $t=Request POST '/tickets' 201 @{assetId=$asset;description='PC-012 RAM failure';priority='NORMAL'} $tokens.user
    $tid=$t.id
    Check ($t.status -eq 'NEW' -and (Request GET "/assets/$asset" 200 $null $tokens.user).status -eq 'REPORTED') 'Report PC-012 creates NEW ticket and marks asset REPORTED'
    $null=Request PUT "/tickets/$tid/assignment" 204 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    $null=Request POST "/tickets/$tid/start" 204 @{version=1} $tokens.tech
    Check ((Query "SELECT status FROM maintenance.tickets WHERE id='$tid';") -eq 'IN_PROGRESS' -and (Request GET "/assets/$asset" 200 $null $tokens.user).status -eq 'MAINTENANCE') 'Assigned TECH starts internal repair'
    $null=Request POST "/tickets/$tid/parts" 403 @{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1} $tokens.other
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '5') 'Unassigned TECH cannot issue parts'
    $shortage=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=6;note='Shortage test'}
    $null=Request POST "/tickets/$tid/parts" 409 $shortage $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '5' -and (Query 'SELECT count(*) FROM maintenance.part_replacements;') -eq '0' -and (Query 'SELECT count(*) FROM maintenance.issue_requests;') -eq '0' -and (Query "SELECT count(*) FROM maintenance.stock_movements WHERE movement_type='OUT';") -eq '0') 'Insufficient stock leaves no partial changes'
    $body=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1;note='Replace PC-012 RAM'}
    $issued=Request POST "/tickets/$tid/parts" 201 $body $tokens.tech
    $replay=Request POST "/tickets/$tid/parts" 201 $body $tokens.tech
    $after=[int](Query "SELECT stock FROM maintenance.parts WHERE id='$part';")
    Check ($issued.id -eq $replay.id -and $issued.movementId -eq $replay.movementId -and $after -eq 4) 'Issue then replay subtracts exactly one RAM'
    Check ((Query 'SELECT count(*) FROM maintenance.part_replacements;') -eq '1' -and (Query 'SELECT count(*) FROM maintenance.issue_requests;') -eq '1' -and (Query "SELECT count(*) FROM maintenance.stock_movements WHERE movement_type='OUT';") -eq '1') 'Replay creates exactly one movement replacement and request result'
    $null=Request POST "/tickets/$tid/parts" 409 @{requestId=$body.requestId;partId=$part;quantity=2;note=$body.note} $tokens.tech
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '4') 'Same key changed payload rejected without stock change'
    $null=Request POST "/tickets/$tid/restore" 204 @{version=2;resolution='Replaced RAM and tested boot successfully'} $tokens.tech
    Check ((Query "SELECT status FROM maintenance.tickets WHERE id='$tid';") -eq 'PENDING_CONFIRMATION' -and (Request GET "/assets/$asset" 200 $null $tokens.user).status -eq 'ACTIVE') 'Restore makes PC-012 ACTIVE pending reporter confirmation'
    $null=Request POST "/tickets/$tid/close" 403 @{version=3} $tokens.tech
    $null=Request POST "/tickets/$tid/close" 204 @{version=3} $tokens.user
    Check ((Query "SELECT status FROM maintenance.tickets WHERE id='$tid';") -eq 'CLOSED') 'Only reporter closes repaired ticket'
    $costs=Request GET "/tickets/$tid/parts/asset-costs" 200 $null $tokens.admin
    $events=@(Request GET "/tickets/$tid/events" 200 $null $tokens.user)
    $history=@(Request GET "/tickets/$tid/parts" 200 $null $tokens.admin)
    Check ($costs.items.Count -eq 1 -and $costs.totalCost -eq 100000 -and $history.Count -eq 1) 'Machine history retains replacement and 100000 cost after closing'
    Check (($events.event_type -join ',') -eq 'CREATED,ASSIGNED,STARTED,RESTORED,CLOSED') 'Complete ordered lifecycle history retained'
    $replay=Request POST "/tickets/$tid/parts" 201 $body $tokens.tech
    $null=Request POST "/tickets/$tid/parts" 409 @{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1} $tokens.tech
    Check ($replay.id -eq $issued.id -and (Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '4') 'Closed ticket permits replay but refuses a new issue'
    $evidence=[ordered]@{session=30;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated temporary database, removed after test';assetCode='PC-012';assetId=$asset;ticketId=$tid;partId=$part;requestId=$body.requestId;stockBefore=$before;stockAfter=$after;finalTicketStatus='CLOSED';finalAssetStatus='ACTIVE';issue=$issued;replacementHistory=$history;events=$events;assetCosts=$costs;checks=$results;passed=$checks}
    $evidenceDir=Join-Path $projectDir 'docs/kiem-thu'
    New-Item -ItemType Directory -Force $evidenceDir | Out-Null
    $evidence | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $evidenceDir 'Buoi_30_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session30 checks passed; evidence saved in docs/kiem-thu/Buoi_30_ket_qua.json"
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
