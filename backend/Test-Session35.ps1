param([int]$Port = 18105, [switch]$WithUi)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session35_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session35-check'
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
    if ($result.Content) { return ([Text.Encoding]::UTF8.GetString($result.RawContentStream.ToArray()) | ConvertFrom-Json) }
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


    $password='S35-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-35@example.com";password=$password;fullName="Session35 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $asset='30000000-0000-0000-0000-000000000010'
    $template=Get-Content (Join-Path $projectDir 'docs/mau/Checklist_ban_giao_bao_tri.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    function Plan($name,$due,$interval=30){return (Request POST '/maintenance-plans' 201 @{assetId=$asset;name=$name;intervalDays=$interval;nextDueDate=$due;assigneeId=$users.tech.id;checklist=$template.checklist} $tokens.admin)}
    $plan=Plan 'Session35 handover' '2032-02-29'
    Check ($plan.checklist.Count -eq 3 -and @($plan.checklist|Where-Object required).Count -eq 2) 'Handover template has two mandatory and one optional item'
    $none=Request POST '/notifications/jobs/reminders' 200 @{asOf='2032-02-25'} $tokens.admin
    $near=Request POST '/notifications/jobs/reminders' 200 @{asOf='2032-02-26'} $tokens.admin
    $again=Request POST '/notifications/jobs/reminders' 200 @{asOf='2032-02-27'} $tokens.admin
    Check ($none.queuedCount -eq 0 -and $near.queuedCount -eq 1 -and $again.queuedCount -eq 0) 'Fake date reminder boundary D-4 D-3 D-2 and deduplication'
    $null=Request POST '/notifications/jobs/run' 200 $null $tokens.admin
    $inbox=Request GET '/notifications' 200 $null $tokens.tech
    Check ($inbox.items.Count -eq 1 -and $inbox.items[0].kind -eq 'PLAN_DUE' -and $inbox.items[0].message.Contains('2032-02-29')) 'Reminder demo arrives for assigned TECH and correct due date'
    $before=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-02-28'} $tokens.admin
    Check ($before.createdCount -eq 0) 'Job before leap-day due date creates no order'
    $due=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-02-29'} $tokens.admin
    $repeat=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-02-29'} $tokens.admin
    $orderId=$due.workOrderIds[0]
    $updated=Request GET "/maintenance-plans/$($plan.id)" 200 $null $tokens.admin
    Check ($due.createdCount -eq 1 -and $repeat.createdCount -eq 0 -and $updated.next_due_date -eq '2032-03-30') 'Leap-day work order once and next interval advances thirty days'
    $empty=Plan 'No due date' $null
    $inactive=Plan 'Inactive plan' '2032-02-29'
    $null=Query "UPDATE maintenance.maintenance_plans SET active=false WHERE id='$($inactive.id)';"
    $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-02-29'} $tokens.admin
    Check ((Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id IN ('$($empty.id)','$($inactive.id)');") -eq '0') 'Undated and inactive plans remain without work orders'
    $order=Request GET "/work-orders/$orderId" 200 $null $tokens.tech
    $null=Request POST "/work-orders/$orderId/complete" 409 @{version=0} $tokens.tech
    foreach($item in @($order.checklist|Where-Object required)){
        $current=Request GET "/work-orders/$orderId" 200 $null $tokens.tech
        $null=Request PATCH "/work-orders/$orderId/checklist/$($item.id)" 204 @{version=$current.version;completed=$true} $tokens.tech
    }
    $current=Request GET "/work-orders/$orderId" 200 $null $tokens.tech
    $null=Request POST "/work-orders/$orderId/complete" 204 @{version=$current.version} $tokens.tech
    $done=Request GET "/work-orders/$orderId" 200 $null $tokens.tech
    Check ($done.status -eq 'COMPLETED' -and $done.completed_at -and !$done.checklist[2].completed) 'Completed checklist demo with optional item left open'
    # A separate incident on exactly the same asset, reported by USER.
    $ticket=Request POST '/tickets' 201 @{assetId=$asset;description='Session35 reported incident';priority='NORMAL'} $tokens.user
    $tid=$ticket.id
    $null=Request PUT "/tickets/$tid/assignment" 204 @{version=0;assigneeId=$users.tech.id} $tokens.admin
    $null=Request POST "/tickets/$tid/start" 204 @{version=1} $tokens.tech
    $null=Request POST "/tickets/$tid/restore" 204 @{version=2;resolution='Checked connections and restored normal operation'} $tokens.tech
    $null=Request POST "/tickets/$tid/close" 204 @{version=3} $tokens.user
    $history=Request GET "/assets/$asset/work-history" 200 $null $tokens.admin
    $incident=@($history.items|Where-Object kind -eq 'INCIDENT')[0]
    $preventive=@($history.items|Where-Object kind -eq 'PREVENTIVE')[0]
    Check ($history.totalElements -eq 2 -and $incident.id -eq $tid -and $incident.status -eq 'CLOSED' -and $preventive.id -eq $orderId -and $preventive.status -eq 'COMPLETED') 'One asset history contains closed reported incident and completed job work order'
    Check ($incident.reporter_name -eq 'Session35 user' -and $incident.events.Count -eq 5 -and $preventive.reporter_name -eq $null -and $preventive.checklist.Count -eq 3 -and $preventive.scheduled_for -eq '2032-02-29') 'History distinguishes source lifecycle and checklist snapshot'
    $techHistory=Request GET "/assets/$asset/work-history" 200 $null $tokens.tech
    $userHistory=Request GET "/assets/$asset/work-history" 200 $null $tokens.user
    $otherHistory=Request GET "/assets/$asset/work-history" 200 $null $tokens.other
    Check ($techHistory.totalElements -eq 2 -and $userHistory.totalElements -eq 1 -and $userHistory.items[0].kind -eq 'INCIDENT' -and $otherHistory.totalElements -eq 0) 'History applies ADMIN TECH reporter visibility before count and pagination'
    $h0=Request GET "/assets/$asset/work-history?size=1&page=0" 200 $null $tokens.admin
    $h1=Request GET "/assets/$asset/work-history?size=1&page=1" 200 $null $tokens.admin
    Check ($h0.totalPages -eq 2 -and $h0.items[0].id -ne $h1.items[0].id) 'Mixed work history paginates without duplicates'
    $null=Request GET "/assets/$asset/work-history?size=0" 400 $null $tokens.admin
    $null=Request GET "/assets/$asset/work-history?page=-1" 400 $null $tokens.admin
    $null=Request GET "/assets/$([guid]::NewGuid())/work-history" 404 $null $tokens.admin
    $null=Request GET "/assets/$asset/work-history" 401
    Check $true 'History validates paging missing assets and authentication'
    # Snapshot stays stable when the original plan template changes.
    $null=Query "UPDATE maintenance.checklist_items SET description='Changed future template' WHERE plan_id='$($plan.id)';"
    $saved=Request GET "/assets/$asset/work-history" 200 $null $tokens.admin
    Check (@($saved.items|Where-Object kind -eq 'PREVENTIVE')[0].checklist[0].description -eq $template.checklist[0].description) 'Handover history preserves performed checklist independently of template edits'
    if($WithUi){
        $env:UI_TEST_EMAIL='tech-35@example.com';$env:UI_TEST_PASSWORD=$password
        $env:UI_SCREENSHOT=Join-Path $projectDir 'docs/kiem-thu/Buoi_35_giao_dien.png'
        try {
            & node (Join-Path $projectDir 'frontend/tests/session35.mjs')
            if($LASTEXITCODE -ne 0){throw 'Real history UI checks failed'}
            Check $true 'Real browser shows both work types and completed checklist after refresh'
        } finally {Remove-Item Env:UI_TEST_EMAIL,Env:UI_TEST_PASSWORD,Env:UI_SCREENSHOT -ErrorAction SilentlyContinue}
    }
    # Date rollover cases use another asset so the handover demo remains exactly two records.
    $asset='30000000-0000-0000-0000-000000000011'
    $late=Plan 'Overdue interval' '2032-01-01'
    $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-03-15'} $tokens.admin
    $latePlan=Request GET "/maintenance-plans/$($late.id)" 200 $null $tokens.admin
    Check ($latePlan.next_due_date -eq '2032-03-31' -and (Query "SELECT count(*) FROM maintenance.work_orders WHERE plan_id='$($late.id)';") -eq '1') 'Overdue dates coalesce one period and advance beyond simulated run date'
    $year=Plan 'Year rollover' '2032-12-31' 1
    $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2032-12-31'} $tokens.admin
    $yp=Request GET "/maintenance-plans/$($year.id)" 200 $null $tokens.admin
    Check ($yp.next_due_date -eq '2033-01-01') 'One-day cycle crosses year boundary correctly'
    @{session=35;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated temporary database';simulatedDueDate='2032-02-29';reminder=$inbox;history=$history;completedOrder=$done;checks=$results;passed=$checks} | ConvertTo-Json -Depth 15 | Set-Content (Join-Path $projectDir 'docs/kiem-thu/Buoi_35_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session35 checks passed."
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
