param([int]$Port = 18101)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session31_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session31-check'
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


    $password='S31-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-31@example.com";password=$password;fullName="Session31 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $asset='30000000-0000-0000-0000-000000000012'
    $body=@{assetId=$asset;name='PC-012 monthly maintenance';intervalDays=30;nextDueDate='2026-12-18';assigneeId=$users.tech.id;checklist=@(@{description='Clean fans and ventilation';required=$true},@{description='Check RAM and boot diagnostics';required=$true},@{description='Check SSD health and free space';required=$false})}
    $plan=Request POST '/maintenance-plans' 201 $body $tokens.admin
    $id=$plan.id
    Check ($plan.asset_code -eq 'PC-012' -and $plan.following_due_date -eq '2027-01-17' -and $plan.checklist.Count -eq 3) 'Plan has PC-012 three checklist items and following date'
    Check (($plan.checklist.position -join ',') -eq '1,2,3' -and $plan.checklist[2].required -eq $false) 'Checklist order and optional item preserved'
    $read=Request GET "/maintenance-plans/$id" 200 $null $tokens.tech
    Check ($read.id -eq $id) 'Assigned TECH reads plan'
    $list=Request GET '/maintenance-plans?page=0&size=1' 200 $null $tokens.tech
    $otherList=Request GET '/maintenance-plans' 200 $null $tokens.other
    Check ($list.totalElements -eq 1 -and $otherList.totalElements -eq 0) 'Plan list scoped to assigned TECH'
    $null=Request GET "/maintenance-plans/$id" 403 $null $tokens.other
    $null=Request GET "/maintenance-plans/$id" 403 $null $tokens.user
    $null=Request POST '/maintenance-plans' 403 $body $tokens.tech
    $null=Request GET '/maintenance-plans' 401
    Check $true 'Unauthorized access and non-admin creation rejected'
    $bad=$body.Clone();$bad.intervalDays=0;$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    $bad=$body.Clone();$bad.nextDueDate='9999-12-31';$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    $bad=$body.Clone();$bad.checklist=@();$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    $bad=$body.Clone();$bad.checklist=@(@{description=' ';required=$true});$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    $bad=$body.Clone();$bad.checklist=@($null);$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    $bad=$body.Clone();$bad.assigneeId=$users.user.id;$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    Check ((Query 'SELECT count(*) FROM maintenance.maintenance_plans;') -eq '1') 'Invalid dates cycles checklists and assignee create no partial plan'
    $bad=$body.Clone();$bad.assetId=[guid]::NewGuid().ToString();$null=Request POST '/maintenance-plans' 404 $bad $tokens.admin
    $null=Request GET "/maintenance-plans/$([guid]::NewGuid())" 404 $null $tokens.admin
    $null=Request GET '/maintenance-plans?size=51' 400 $null $tokens.admin
    Check $true 'Missing asset plan and invalid pagination rejected'
    $null=Query "UPDATE maintenance.users SET active=false WHERE id='$($users.other.id)';"
    $bad=$body.Clone();$bad.assigneeId=$users.other.id;$null=Request POST '/maintenance-plans' 400 $bad $tokens.admin
    Check $true 'Inactive TECH cannot receive plan'
    $null=Query "ALTER TABLE maintenance.checklist_items ADD CONSTRAINT session31_fail CHECK(false) NOT VALID;"
    $null=Request POST '/maintenance-plans' 400 $body $tokens.admin
    $null=Query 'ALTER TABLE maintenance.checklist_items DROP CONSTRAINT session31_fail;'
    Check ((Query 'SELECT count(*) FROM maintenance.maintenance_plans;') -eq '1' -and (Query 'SELECT count(*) FROM maintenance.checklist_items;') -eq '3') 'Checklist insert failure rolls back entire plan'
    $again=Request GET "/maintenance-plans/$id" 200 $null $tokens.admin
    Check ($again.next_due_date -eq '2026-12-18' -and (Query 'SELECT count(*) FROM maintenance.work_orders;') -eq '0') 'Preview does not advance due date or generate work orders'
    $evidenceDir=Join-Path $projectDir 'docs/kiem-thu';New-Item -ItemType Directory -Force $evidenceDir | Out-Null
    @{session=31;executedAt=(Get-Date).ToUniversalTime().ToString('o');environment='isolated database removed after test';plan=$plan;checks=$results;passed=$checks} | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $evidenceDir 'Buoi_31_ket_qua.json') -Encoding UTF8
    Write-Output "SUCCESS: $checks session31 checks passed."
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
