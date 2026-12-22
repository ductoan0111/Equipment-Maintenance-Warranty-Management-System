param([int]$Port = 18102)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session32_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session32-check'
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
    $process = Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"' + $jar + '"'), '--spring.profiles.active=dev', '--app.maintenance-job.enabled=false', "--server.port=$Port") -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $ready = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        if ($process.HasExited) { throw "Backend failed. Read $out and $err" }
        if ((Test-Path $out) -and (Select-String -Path $out -Pattern 'Started EquipmentMaintenanceApplication' -Quiet)) { $ready = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $ready) { throw 'Backend startup timed out.' }


    $password='S32-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-32@example.com";password=$password;fullName="Session32 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $asset='30000000-0000-0000-0000-000000000012'
    function Plan($name,$due){return (Request POST '/maintenance-plans' 201 @{assetId=$asset;name=$name;intervalDays=30;nextDueDate=$due;assigneeId=$users.tech.id;checklist=@(@{description='Clean fans';required=$true},@{description='Test RAM';required=$true},@{description='Check SSD';required=$false})} $tokens.admin)}
    $due=Plan 'Due now' '2026-12-18'
    $future=Plan 'Future' '2027-01-01'
    $draft=Plan 'No schedule' $null
    $inactive=Plan 'Inactive' '2026-12-18'
    $null=Query "UPDATE maintenance.maintenance_plans SET active=false WHERE id='$($inactive.id)';"
    $run=@{asOf='2026-12-18'}
    $first=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    $second=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    Check ($first.createdCount -eq 1 -and $second.createdCount -eq 0) 'Two runs on same date create one work order'
    $wo=$first.workOrderIds[0]
    $detail=Request GET "/work-orders/$wo" 200 $null $tokens.tech
    Check ($detail.status -eq 'PENDING' -and $detail.scheduled_for -eq '2026-12-18' -and $detail.checklist.Count -eq 3) 'Work order snapshots three checklist items'
    $p=Request GET "/maintenance-plans/$($due.id)" 200 $null $tokens.admin
    Check ($p.next_due_date -eq '2027-01-17' -and $p.version -eq 1) 'Due date and version advance exactly once'
    Check ((Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id IN ('$($future.id)','$($draft.id)','$($inactive.id)');") -eq '0' -and (Query "SELECT count(*) FROM maintenance.maintenance_plans WHERE id='$($draft.id)' AND next_due_date IS NULL;") -eq '1' -and (Query "SELECT next_due_date FROM maintenance.maintenance_plans WHERE id='$($future.id)';") -eq '2027-01-01') 'Future undated inactive plans remain unchanged'
    $null=Query "UPDATE maintenance.checklist_items SET description='Changed template' WHERE plan_id='$($due.id)';"
    $detail=Request GET "/work-orders/$wo" 200 $null $tokens.tech
    Check ($detail.checklist[0].description -eq 'Clean fans') 'Existing work order checklist independent of template edits'
    $null=Request POST '/maintenance-plans/jobs/run' 403 $run $tokens.tech
    $null=Request POST '/maintenance-plans/jobs/run' 403 $run $tokens.user
    $null=Request POST '/maintenance-plans/jobs/run' 401 $run
    $null=Request GET "/work-orders/$wo" 403 $null $tokens.other
    $hidden=Request GET '/work-orders' 200 $null $tokens.other
    Check ($hidden.totalElements -eq 0) 'Admin-only job and assigned-only work order access'
    # Two simultaneous HTTP calls against two connections.
    $parallel=Plan 'Parallel' '2026-12-18'
    Add-Type -AssemblyName System.Net.Http
    $client=New-Object System.Net.Http.HttpClient
    try {
        $tasks=@();$messages=@()
        for($i=0;$i -lt 2;$i++){
            $m=New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post,"http://127.0.0.1:$Port/api/maintenance-plans/jobs/run")
            $m.Headers.Authorization=New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer',$tokens.admin)
            $m.Content=New-Object System.Net.Http.StringContent(($run|ConvertTo-Json),[Text.Encoding]::UTF8,'application/json')
            $messages+=$m;$tasks+=$client.SendAsync($m)
        }
        $created=0
        foreach($task in $tasks){$r=$task.GetAwaiter().GetResult();if([int]$r.StatusCode -ne 200){throw 'Concurrent run failed'};$created+=($r.Content.ReadAsStringAsync().GetAwaiter().GetResult()|ConvertFrom-Json).createdCount;$r.Dispose()}
        foreach($m in $messages){$m.Dispose()}
        Check ($created -eq 1 -and (Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($parallel.id)';") -eq '1') 'Concurrent jobs cannot create duplicate work orders'
    } finally {$client.Dispose()}
    $rollback=Plan 'Rollback' '2026-12-18'
    $null=Query "ALTER TABLE maintenance.work_order_checklist_items ADD CONSTRAINT session32_fail CHECK(false) NOT VALID;"
    $null=Request POST '/maintenance-plans/jobs/run' 400 $run $tokens.admin
    $null=Query 'ALTER TABLE maintenance.work_order_checklist_items DROP CONSTRAINT session32_fail;'
    Check ((Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($rollback.id)';") -eq '0' -and (Query "SELECT next_due_date FROM maintenance.maintenance_plans WHERE id='$($rollback.id)';") -eq '2026-12-18') 'Checklist failure rolls back order and schedule'
    $retry=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    Check ($retry.createdCount -eq 1) 'Retry succeeds after rollback'
    # UNIQUE constraint also protects a stale manually reset cursor.
    $null=Query "UPDATE maintenance.maintenance_plans SET next_due_date='2026-12-18' WHERE id='$($rollback.id)';"
    $repair=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    Check ($repair.createdCount -eq 0 -and (Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($rollback.id)';") -eq '1') 'Unique plan and scheduled date protects stale cursor'
    $overdue=Plan 'Overdue' '2026-10-01'
    $late=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    Check ($late.createdCount -eq 1 -and (Query "SELECT next_due_date FROM maintenance.maintenance_plans WHERE id='$($overdue.id)';") -eq '2026-12-30') 'Overdue plan creates one order and advances beyond run date'
    $blocked=Plan 'Locked technician' '2026-12-18'
    $null=Query "UPDATE maintenance.users SET active=false WHERE id='$($users.tech.id)';"
    $skipped=Request POST '/maintenance-plans/jobs/run' 200 $run $tokens.admin
    Check ($skipped.createdCount -eq 0 -and $skipped.skipped.Count -eq 1 -and (Query "SELECT next_due_date FROM maintenance.maintenance_plans WHERE id='$($blocked.id)';") -eq '2026-12-18') 'Invalid assignee retains due plan for review'
    $null=Query "UPDATE maintenance.users SET active=true WHERE id='$($users.tech.id)';"
    $null=Request POST '/maintenance-plans/jobs/run' 400 @{asOf='9999-12-31'} $tokens.admin
    # Restart the isolated server with the actual scheduler enabled (no HTTP trigger).
    $auto=Plan 'Automatic scheduler' '2026-12-18'
    Stop-Process -Id $process.Id;$process.WaitForExit()
    $autoOut=Join-Path $logDir 'scheduler.log';$autoErr=Join-Path $logDir 'scheduler.err.log'
    $process=Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"'+$jar+'"'), '--spring.profiles.active=dev', "--server.port=$Port", '--app.maintenance-job.enabled=true', '--app.maintenance-job.initial-delay-ms=500', '--app.maintenance-job.delay-ms=500') -WindowStyle Hidden -PassThru -RedirectStandardOutput $autoOut -RedirectStandardError $autoErr
    $scheduled=$false
    for($i=0;$i -lt 60;$i++){
        if($process.HasExited){throw 'Scheduled server failed'}
        if((Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($auto.id)';") -eq '1'){$scheduled=$true;break}
        Start-Sleep -Seconds 1
    }
    Check $scheduled 'Actual scheduler generates work order without manual HTTP request'
    Start-Sleep -Seconds 2
    Check ((Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($auto.id)';") -eq '1') 'Repeated scheduler ticks do not duplicate work order'
    $evidenceDir=Join-Path $projectDir 'docs/kiem-thu';New-Item -ItemType Directory -Force $evidenceDir | Out-Null
    @{session=32;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated temporary database';firstRun=$first;secondRun=$second;workOrder=$detail;checks=$results;passed=$checks} | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $evidenceDir 'Buoi_32_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session32 checks passed."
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
