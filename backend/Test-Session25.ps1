param([int]$Port = 18095)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session25_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session25-check'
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
    $ticket=Request POST '/tickets' 201 @{assetId='30000000-0000-0000-0000-000000000010';description='Workflow test';priority='HIGH'} $tokens.user
    $id=$ticket.id
    $assignment=@{assigneeId=$users.tech.id;version=0}
    $null=Request PUT "/tickets/$id/assignment" 403 $assignment $tokens.user
    $null=Request PUT "/tickets/$id/assignment" 403 $assignment $tokens.tech
    $null=Request GET '/tickets/work' 403 $null $tokens.user
    Check $true 'USER cannot manage and TECH cannot assign'
    $null=Request PUT "/tickets/$id/assignment" 400 @{assigneeId=$users.user.id;version=0} $tokens.admin
    $null=Query "UPDATE maintenance.users SET active=false WHERE id='$($users.other.id)';"
    $null=Request PUT "/tickets/$id/assignment" 400 @{assigneeId=$users.other.id;version=0} $tokens.admin
    $null=Query "UPDATE maintenance.users SET active=true WHERE id='$($users.other.id)';"
    Check $true 'Non-TECH and inactive assignees rejected'
    $null=Request PUT "/tickets/$id/assignment" 204 $assignment $tokens.admin
    $queue=Request GET '/tickets/work' 200 $null $tokens.tech
    $outside=Request GET '/tickets/work' 200 $null $tokens.other
    Check ($queue.items[0].id -eq $id -and $outside.totalElements -eq 0) 'Only assigned TECH sees work queue'
    $null=Request GET "/tickets/$id/events" 403 $null $tokens.other
    $null=Request POST "/tickets/$id/start" 403 @{version=1} $tokens.other
    $null=Request POST "/tickets/$id/start" 403 @{version=1} $tokens.user
    $null=Request POST "/tickets/$id/restore" 409 @{version=1;resolution='skip'} $tokens.tech
    $null=Request POST "/tickets/$id/start" 409 @{version=0} $tokens.tech
    Check $true 'Outsiders, skipped transitions and stale version rejected'
    $null=Request POST "/tickets/$id/start" 204 @{version=1} $tokens.tech
    Check ((Query "SELECT status FROM maintenance.assets WHERE code='PC-010';") -eq 'MAINTENANCE') 'Start changes asset to MAINTENANCE'
    $null=Request PUT "/tickets/$id/assignment" 409 @{version=2;assigneeId=$users.other.id} $tokens.admin
    $null=Request POST "/tickets/$id/restore" 400 @{version=2;resolution=' '} $tokens.tech
    Check $true 'Cannot reassign started ticket or omit repair result'
    $null=Request POST "/tickets/$id/restore" 204 @{version=2;resolution='Replaced power cable and verified operation'} $tokens.tech
    Check ((Query "SELECT status FROM maintenance.assets WHERE code='PC-010';") -eq 'ACTIVE') 'Restore returns asset to ACTIVE'
    Check ((Query "SELECT count(*) FROM maintenance.tickets WHERE id='$id' AND status='PENDING_CONFIRMATION' AND restored_at IS NOT NULL AND due_at=created_at+interval '4 hours' AND resolution<>'';") -eq '1') 'Repair result and restoration time persist; SLA unchanged'
    $events=@(Request GET "/tickets/$id/events" 200 $null $tokens.user)
    Check ($events.Count -eq 4 -and ($events.event_type -join ',') -eq 'CREATED,ASSIGNED,STARTED,RESTORED' -and ($events.sequence_no -join ',') -eq '1,2,3,4') 'History preserves full transition order'
    Check ($events[1].actor_id -eq $users.admin.id -and $events[1].assignee_id -eq $users.tech.id -and $events[2].actor_id -eq $users.tech.id -and $events[3].note) 'History records assigning admin, technician and repair result'
    $null=Request POST "/tickets/$id/restore" 409 @{version=3;resolution='repeat'} $tokens.tech
    Check ((Query "SELECT count(*) FROM maintenance.ticket_events WHERE ticket_id='$id';") -eq '4') 'Repeated action adds no event'
    $null=Request POST "/tickets/$id/close" 403 @{version=3} $tokens.tech
    $null=Request POST "/tickets/$id/close" 204 @{version=3} $tokens.user
    Check ((Query "SELECT count(*) FROM maintenance.tickets WHERE id='$id' AND status='CLOSED' AND closed_at>=restored_at AND repair_route='INTERNAL';") -eq '1') 'Internal repair confirmed and closed'
    $null=Query "UPDATE maintenance.warranties SET end_date=current_date-1 WHERE asset_id='30000000-0000-0000-0000-000000000010'; INSERT INTO maintenance.warranties(id,asset_id,end_date) VALUES(gen_random_uuid(),'30000000-0000-0000-0000-000000000010',current_date-1) ON CONFLICT(asset_id) DO NOTHING;"
    $new=Request POST '/tickets' 201 @{assetId='30000000-0000-0000-0000-000000000010';description='Warranty flow';priority='NORMAL'} $tokens.user
    $wid=$new.id
    $null=Request PUT "/tickets/$wid/assignment" 204 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    $null=Request POST "/tickets/$wid/warranty" 409 @{version=1} $tokens.tech
    $null=Query "UPDATE maintenance.warranties SET end_date=current_date+30 WHERE asset_id='30000000-0000-0000-0000-000000000010';"
    $null=Request POST "/tickets/$wid/warranty" 403 @{version=1} $tokens.other
    $null=Request POST "/tickets/$wid/warranty" 204 @{version=1} $tokens.tech
    $null=Request POST "/tickets/$wid/close" 409 @{version=2} $tokens.user
    $null=Request POST "/tickets/$wid/restore" 204 @{version=2;resolution='Vendor repaired and tested'} $tokens.tech
    $null=Request POST "/tickets/$wid/close" 409 @{version=2} $tokens.user
    $null=Request POST "/tickets/$wid/close" 204 @{version=3} $tokens.user
    Check ((Query "SELECT count(*) FROM maintenance.tickets WHERE id='$wid' AND status='CLOSED' AND closed_at>=restored_at AND repair_route='WARRANTY';") -eq '1') 'Warranty repair confirmed and closed'
    $history=@(Request GET "/tickets/$wid/events" 200 $null $tokens.user)
    Check (($history.event_type -join ',') -eq 'CREATED,ASSIGNED,SENT_WARRANTY,RESTORED,CLOSED') 'Warranty history complete'
    if($env:S24_BROWSER){$env:S24_PASSWORD=$password;& node $env:S24_BROWSER;if($LASTEXITCODE -ne 0){throw 'Browser check failed'};Remove-Item Env:S24_PASSWORD}
    Write-Output "SUCCESS: $checks session25 HTTP/SQL checks passed."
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
