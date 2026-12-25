param([int]$Port = 18104, [switch]$WithUi)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session34_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session34-check'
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
    $process = Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"' + $jar + '"'), '--spring.profiles.active=dev', '--app.maintenance-job.enabled=false', '--app.notifications.enabled=false', "--server.port=$Port") -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $ready = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        if ($process.HasExited) { throw "Backend failed. Read $out and $err" }
        if ((Test-Path $out) -and (Select-String -Path $out -Pattern 'Started EquipmentMaintenanceApplication' -Quiet)) { $ready = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $ready) { throw 'Backend startup timed out.' }


    $password='S34-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-34@example.com";password=$password;fullName="Session34 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $asset='30000000-0000-0000-0000-000000000012'
    function Plan($name,$due){return (Request POST '/maintenance-plans' 201 @{assetId=$asset;name=$name;intervalDays=30;nextDueDate=$due;assigneeId=$users.tech.id;checklist=@(@{description='Clean fans';required=$true})} $tokens.admin)}
    $due=Plan 'Session34 due' '2030-01-01'
    $job=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2030-01-01'} $tokens.admin
    $wo=$job.workOrderIds[0]
    $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2030-01-01'} $tokens.admin
    $inbox=Request GET '/notifications' 200 $null $tokens.tech
    Check ($inbox.totalElements -eq 0 -and (Query "SELECT count(*) FROM maintenance.notification_jobs WHERE kind='WORK_ORDER_ASSIGNED';") -eq '1') 'Stopped worker retains one assignment job without delivering inbox'
    $future=Plan 'Session34 upcoming' '2030-01-03'
    $far=Plan 'Future outside reminder window' '2030-01-05'
    $draft=Plan 'No schedule' $null
    $remind=Request POST '/notifications/jobs/reminders' 200 @{asOf='2030-01-01'} $tokens.admin
    $again=Request POST '/notifications/jobs/reminders' 200 @{asOf='2030-01-02'} $tokens.admin
    Check ($remind.queuedCount -eq 1 -and $again.queuedCount -eq 1) 'Reminder window includes near dates and one later date enters next window'
    $same=Request POST '/notifications/jobs/reminders' 200 @{asOf='2030-01-02'} $tokens.admin
    Check ($same.queuedCount -eq 0 -and (Query "SELECT count(*) FROM maintenance.notification_jobs WHERE event_key LIKE 'plan-due:$($future.id):%';") -eq '1') 'Same plan occurrence sends only one reminder across days'
    $null=Request POST '/notifications/jobs/reminders' 400 @{asOf='9999-12-31'} $tokens.admin
    $null=Request POST '/notifications/jobs/run' 403 $null $tokens.tech
    $null=Request GET '/notifications/jobs' 403 $null $tokens.user
    $null=Request GET '/notifications' 401
    Check $true 'Only ADMIN controls jobs and anonymous inbox access is rejected'
    # Assignment event and queue record must commit atomically.
    $t=Request POST '/tickets' 201 @{assetId='30000000-0000-0000-0000-000000000010';description='Session34 assignment';priority='NORMAL'} $tokens.user
    $tid=$t.id
    $null=Query "ALTER TABLE maintenance.notification_jobs ADD CONSTRAINT session34_block CHECK(kind<>'TICKET_ASSIGNED') NOT VALID;"
    $null=Request PUT "/tickets/$tid/assignment" 400 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    Check ((Query "SELECT count(*) FROM maintenance.tickets WHERE id='$tid' AND assignee_id IS NULL AND version=0;") -eq '1' -and (Query "SELECT count(*) FROM maintenance.ticket_events WHERE ticket_id='$tid' AND event_type='ASSIGNED';") -eq '0') 'Enqueue failure rolls back assignment and event history'
    $null=Query 'ALTER TABLE maintenance.notification_jobs DROP CONSTRAINT session34_block;'
    $null=Request PUT "/tickets/$tid/assignment" 204 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    $null=Request PUT "/tickets/$tid/assignment" 409 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    Check ((Query "SELECT count(*) FROM maintenance.notification_jobs WHERE kind='TICKET_ASSIGNED';") -eq '1') 'Ticket assignment queues once and stale replay cannot duplicate'
    $first=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    $repeat=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    $inbox=Request GET '/notifications' 200 $null $tokens.tech
    Check ($first.deliveredCount -eq 4 -and $repeat.deliveredCount -eq 0 -and $inbox.unreadCount -eq 4) 'Manual worker drains persisted jobs once'
    $other=Request GET '/notifications' 200 $null $tokens.other
    $user=Request GET '/notifications' 200 $null $tokens.user
    $admin=Request GET '/notifications' 200 $null $tokens.admin
    Check ($other.totalElements -eq 0 -and $user.totalElements -eq 0 -and $admin.totalElements -eq 0) 'Notifications arrive only in recipient inbox even for ADMIN'
    $notification=$inbox.items[0].id
    $null=Request PATCH "/notifications/$notification/read" 404 $null $tokens.other
    $null=Request PATCH "/notifications/$notification/read" 404 $null $tokens.admin
    $null=Request PATCH "/notifications/$notification/read" 204 $null $tokens.tech
    $stamp=Query "SELECT read_at FROM maintenance.notifications WHERE id='$notification';"
    $null=Request PATCH "/notifications/$notification/read" 204 $null $tokens.tech
    $unread=Request GET '/notifications?unreadOnly=true' 200 $null $tokens.tech
    Check ($unread.totalElements -eq 3 -and $unread.unreadCount -eq 3 -and $stamp -eq (Query "SELECT read_at FROM maintenance.notifications WHERE id='$notification';")) 'Read operation is recipient-only idempotent and unread filter persists'
    $p0=Request GET '/notifications?size=2&page=0' 200 $null $tokens.tech
    $p1=Request GET '/notifications?size=2&page=1' 200 $null $tokens.tech
    Check ($p0.items.Count -eq 2 -and $p1.items.Count -eq 2 -and @($p0.items.id|Where-Object {$_ -in $p1.items.id}).Count -eq 0) 'Inbox pagination is stable without duplicates'
    # Recover a previously delivered job: uniqueness still prevents a second inbox row.
    $null=Query "UPDATE maintenance.notification_jobs SET status='PENDING',available_at=now() WHERE kind='WORK_ORDER_ASSIGNED';"
    $null=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    Check ((Query "SELECT count(*) FROM maintenance.notifications WHERE kind='WORK_ORDER_ASSIGNED';") -eq '1') 'Delivery replay cannot duplicate an existing notification'
    $failedId=[guid]::NewGuid().ToString()
    $null=Query "INSERT INTO maintenance.notification_jobs(id,event_key,recipient_id,kind,title,message,target_path) VALUES('$failedId','forced-failure','$($users.tech.id)','TEST','forced failure','Retry demonstration','/maintenance'); ALTER TABLE maintenance.notifications ADD CONSTRAINT session34_fail CHECK(title<>'forced failure') NOT VALID;"
    $fail=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    Check ($fail.failedCount -eq 1 -and (Query "SELECT count(*) FROM maintenance.notification_jobs WHERE id='$failedId' AND attempts=1 AND status='PENDING' AND available_at>now() AND last_error IS NOT NULL;") -eq '1' -and (Query "SELECT count(*) FROM maintenance.notifications WHERE job_id='$failedId';") -eq '0') 'Delivery error rolls back inbox and records delayed retry'
    $early=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    Check ($early.failedCount -eq 0) 'Worker respects retry backoff'
    for($i=0;$i -lt 7;$i++){
        $null=Query "UPDATE maintenance.notification_jobs SET available_at=now() WHERE id='$failedId';"
        $null=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    }
    $queue=Request GET '/notifications/jobs' 200 $null $tokens.admin
    Check ((Query "SELECT status FROM maintenance.notification_jobs WHERE id='$failedId';") -eq 'FAILED' -and $queue.failed[0].attempts -eq 8) 'After eight failures job is retained for ADMIN retry'
    $null=Query 'ALTER TABLE maintenance.notifications DROP CONSTRAINT session34_fail;'
    $null=Request POST "/notifications/jobs/$failedId/retry" 403 $null $tokens.tech
    $null=Request POST "/notifications/jobs/$failedId/retry" 204 $null $tokens.admin
    $null=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    Check ((Query "SELECT count(*) FROM maintenance.notifications WHERE job_id='$failedId';") -eq '1') 'ADMIN retry delivers retained failed job after cause resolved'
    # Two workers run concurrently against pending jobs.
    $null=Query "UPDATE maintenance.notification_jobs SET status='PENDING',available_at=now() WHERE kind='PLAN_DUE';"
    Add-Type -AssemblyName System.Net.Http
    $client=New-Object System.Net.Http.HttpClient
    try {
        $tasks=@();$messages=@()
        for($i=0;$i -lt 2;$i++){
            $m=New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post,"http://127.0.0.1:$Port/api/notifications/jobs/run")
            $m.Headers.Authorization=New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer',$tokens.admin)
            $messages+=$m;$tasks+=$client.SendAsync($m)
        }
        foreach($task in $tasks){$r=$task.GetAwaiter().GetResult();if([int]$r.StatusCode -ne 200){throw 'Concurrent worker failed'};$r.Dispose()}
        foreach($m in $messages){$m.Dispose()}
        Check ((Query 'SELECT count(*) FROM maintenance.notifications;') -eq '5') 'Concurrent workers and replay preserve one inbox row per event'
    } finally {$client.Dispose()}
    # Stop/restart application, then let the actual scheduled worker drain a queued event.
    $resume=Plan 'Session34 resume worker' '2030-01-01'
    $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2030-01-01'} $tokens.admin
    $pending=Query "SELECT id FROM maintenance.notification_jobs WHERE status='PENDING';"
    Stop-Process -Id $process.Id;$process.WaitForExit()
    $autoOut=Join-Path $logDir 'worker.log';$autoErr=Join-Path $logDir 'worker.err.log'
    $process=Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"'+$jar+'"'), '--spring.profiles.active=dev', "--server.port=$Port", '--app.maintenance-job.enabled=false', '--app.notifications.enabled=true', '--app.notifications.initial-delay-ms=500', '--app.notifications.delay-ms=500') -WindowStyle Hidden -PassThru -RedirectStandardOutput $autoOut -RedirectStandardError $autoErr
    $delivered=$false
    for($i=0;$i -lt 60;$i++){
        if($process.HasExited){throw 'Worker server failed'}
        if((Query "SELECT count(*) FROM maintenance.notifications WHERE job_id='$pending';") -eq '1'){$delivered=$true;break}
        Start-Sleep -Seconds 1
    }
    Check $delivered 'Actual worker restart drains durable queue without manual API call'
    Start-Sleep -Seconds 2
    Check ((Query "SELECT count(*) FROM maintenance.notifications WHERE job_id='$pending';") -eq '1') 'Repeated worker ticks do not duplicate inbox'
    if($WithUi){
        $env:UI_TEST_EMAIL='tech-34@example.com';$env:UI_TEST_PASSWORD=$password
        $env:UI_SCREENSHOT=Join-Path $projectDir 'docs/kiem-thu/Buoi_34_giao_dien.png'
        try {
            & node (Join-Path $projectDir 'frontend/tests/session34.mjs')
            if($LASTEXITCODE -ne 0){throw 'Real inbox UI checks failed'}
            Check ((Query "SELECT count(*) FROM maintenance.notifications WHERE read_at IS NOT NULL;") -ge 2) 'Real browser marks read and refresh retains inbox state'
        } finally {Remove-Item Env:UI_TEST_EMAIL,Env:UI_TEST_PASSWORD,Env:UI_SCREENSHOT -ErrorAction SilentlyContinue}
    }
    $final=Request POST '/auth/login' 200 @{email='tech-34@example.com';password=$password}
    $inbox=Request GET '/notifications' 200 $null $final.accessToken
    @{session=34;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated temporary database';inbox=$inbox;checks=$results;passed=$checks} | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $projectDir 'docs/kiem-thu/Buoi_34_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session34 checks passed."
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
