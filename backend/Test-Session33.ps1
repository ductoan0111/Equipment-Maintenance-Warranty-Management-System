param([int]$Port = 18103, [switch]$WithUi)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session33_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session33-check'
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


    $password='S33-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-33@example.com";password=$password;fullName="Session33 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $asset='30000000-0000-0000-0000-000000000012'
    $plan=Request POST '/maintenance-plans' 201 @{assetId=$asset;name='Session33 checklist';intervalDays=30;nextDueDate='2026-12-21';assigneeId=$users.tech.id;checklist=@(@{description='Clean fans';required=$true},@{description='Test RAM';required=$true},@{description='Check SSD';required=$false})} $tokens.admin
    $job=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2026-12-21'} $tokens.admin
    $id=$job.workOrderIds[0]
    $d=Request GET "/work-orders/$id" 200 $null $tokens.tech
    $a=$d.checklist[0].id;$b=$d.checklist[1].id;$optional=$d.checklist[2].id
    $list=Request GET '/work-orders?weekStart=2026-12-21' 200 $null $tokens.tech
    Check ($list.totalElements -eq 1 -and $list.items[0].asset_code -eq 'PC-012') 'Weekly list includes asset and plan labels'
    $none=Request GET '/work-orders?weekStart=2026-12-14' 200 $null $tokens.admin
    Check ($none.totalElements -eq 0) 'Exclusive upper week boundary'
    $filtered=Request GET "/work-orders?weekStart=2026-12-21&assigneeId=$($users.other.id)" 200 $null $tokens.admin
    Check ($filtered.totalElements -eq 0) 'Technician filter excludes other assignee'
    $hidden=Request GET "/work-orders?assigneeId=$($users.tech.id)" 200 $null $tokens.other
    Check ($hidden.totalElements -eq 0) 'TECH cannot widen scope using assignee filter'
    $techs=Request GET '/work-orders/technicians' 200 $null $tokens.tech
    Check (@($techs).Count -eq 1 -and $techs[0].id -eq $users.tech.id) 'TECH filter options restricted to self'
    $null=Request POST "/work-orders/$id/complete" 409 @{version=0} $tokens.tech
    Check ((Query "SELECT status FROM maintenance.work_orders WHERE id='$id';") -eq 'PENDING') 'API rejects incomplete mandatory checklist without changing state'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 403 @{completed=$true;version=0} $tokens.other
    $null=Request PATCH "/work-orders/$id/checklist/$a" 403 @{completed=$true;version=0} $tokens.user
    $null=Request POST "/work-orders/$id/complete" 403 @{version=0} $tokens.other
    $null=Request POST "/work-orders/$id/complete" 401 @{version=0}
    Check ((Query "SELECT version FROM maintenance.work_orders WHERE id='$id';") -eq '0') 'Unauthorized checklist and completion writes rejected'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 400 @{version=0} $tokens.tech
    $null=Request POST "/work-orders/$id/complete" 400 @{} $tokens.tech
    $null=Request PATCH "/work-orders/$id/checklist/$([guid]::NewGuid())" 404 @{completed=$true;version=0} $tokens.tech
    Check ((Query "SELECT version FROM maintenance.work_orders WHERE id='$id';") -eq '0') 'Invalid payload or unrelated item leaves version unchanged'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 204 @{completed=$true;version=0} $tokens.tech
    $d=Request GET "/work-orders/$id" 200 $null $tokens.tech
    Check ($d.status -eq 'IN_PROGRESS' -and $d.version -eq 1 -and $d.checklist[0].completed -and $d.checklist[0].completed_by -eq $users.tech.id -and $d.checklist[0].completed_at) 'Tick persists with actor timestamp and starts work'
    $null=Request PATCH "/work-orders/$id/checklist/$b" 409 @{completed=$true;version=0} $tokens.tech
    Check ((Query "SELECT completed FROM maintenance.work_order_checklist_items WHERE id='$b';") -eq 'f') 'Stale version cannot overwrite checklist'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 204 @{completed=$false;version=1} $tokens.tech
    Check ((Query "SELECT count(*) FROM maintenance.work_order_checklist_items WHERE id='$a' AND NOT completed AND completed_by IS NULL AND completed_at IS NULL;") -eq '1') 'Untick clears completion audit fields'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 204 @{completed=$true;version=2} $tokens.tech
    $null=Request POST "/work-orders/$id/complete" 409 @{version=3} $tokens.tech
    $null=Request PATCH "/work-orders/$id/checklist/$b" 204 @{completed=$true;version=3} $tokens.tech
    $null=Request POST "/work-orders/$id/complete" 204 @{version=4} $tokens.tech
    $d=Request GET "/work-orders/$id" 200 $null $tokens.tech
    Check ($d.status -eq 'COMPLETED' -and $d.completed_at -and !$d.checklist[2].completed -and $d.version -eq 5) 'Completion allows unfinished optional item and persists timestamp'
    $null=Request PATCH "/work-orders/$id/checklist/$a" 409 @{completed=$false;version=5} $tokens.tech
    $null=Request POST "/work-orders/$id/complete" 409 @{version=5} $tokens.admin
    Check ((Query "SELECT version FROM maintenance.work_orders WHERE id='$id';") -eq '5') 'Completed order cannot be modified or completed twice'
    $null=Request GET '/work-orders?weekStart=9999-12-31' 400 $null $tokens.admin
    $null=Request GET '/work-orders?size=100' 400 $null $tokens.admin
    Check $true 'Date and pagination bounds validated'
    # Complete and untick race with same version: only one is allowed to succeed.
    $null=Query "UPDATE maintenance.work_orders SET status='IN_PROGRESS',completed_at=NULL,version=6 WHERE id='$id';"
    Add-Type -AssemblyName System.Net.Http
    $client=New-Object System.Net.Http.HttpClient
    try {
        $messages=@();$tasks=@()
        foreach($op in @(@{method='POST';path="/work-orders/$id/complete";body=@{version=6}},@{method='PATCH';path="/work-orders/$id/checklist/$a";body=@{version=6;completed=$false}})){
            $m=New-Object System.Net.Http.HttpRequestMessage((New-Object System.Net.Http.HttpMethod($op.method)),"http://127.0.0.1:$Port/api$($op.path)")
            $m.Headers.Authorization=New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer',$tokens.tech)
            $m.Content=New-Object System.Net.Http.StringContent(($op.body|ConvertTo-Json),[Text.Encoding]::UTF8,'application/json')
            $messages+=$m;$tasks+=$client.SendAsync($m)
        }
        $codes=@();foreach($task in $tasks){$r=$task.GetAwaiter().GetResult();$codes += [int]$r.StatusCode;$r.Dispose()}
        foreach($m in $messages){$m.Dispose()}
        Check (($codes|Sort-Object) -join ',' -eq '204,409' -and (Query "SELECT count(*) FROM maintenance.work_orders w WHERE w.id='$id' AND status='COMPLETED' AND EXISTS(SELECT 1 FROM maintenance.work_order_checklist_items c WHERE c.work_order_id=w.id AND required AND NOT completed);") -eq '0') 'Concurrent complete and untick cannot violate mandatory checklist'
    } finally {$client.Dispose()}
    if($WithUi){
        $uiPlan=Request POST '/maintenance-plans' 201 @{assetId=$asset;name='UI Session33';intervalDays=30;nextDueDate='2026-12-21';assigneeId=$users.tech.id;checklist=@(@{description='Clean fans';required=$true},@{description='Test RAM';required=$true},@{description='Check SSD';required=$false})} $tokens.admin
        $null=Request POST '/maintenance-plans/jobs/run' 200 @{asOf='2026-12-21'} $tokens.admin
        $env:UI_TEST_EMAIL='tech-33@example.com';$env:UI_TEST_PASSWORD=$password
        $env:UI_SCREENSHOT=Join-Path $projectDir 'docs/kiem-thu/Buoi_33_giao_dien.png'
        try {
            & node (Join-Path $projectDir 'frontend/tests/session33.mjs')
            if($LASTEXITCODE -ne 0){throw 'Real UI checks failed'}
            Check ((Query "SELECT status FROM maintenance.work_orders WHERE plan_id='$($uiPlan.id)';") -eq 'COMPLETED') 'Real browser TECH completes checklist and refresh retains SQL data'
        } finally {Remove-Item Env:UI_TEST_EMAIL,Env:UI_TEST_PASSWORD,Env:UI_SCREENSHOT -ErrorAction SilentlyContinue}
    }
    @{session=33;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated temporary database';workOrder=$d;checks=$results;passed=$checks} | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $projectDir 'docs/kiem-thu/Buoi_33_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session33 checks passed."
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
