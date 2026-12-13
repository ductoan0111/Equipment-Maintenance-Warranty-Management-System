param([int]$Port = 18084)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session14_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session14-check'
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
function Request([string]$method, [string]$path, [int]$expected, $body = $null) {
    $arguments = @{ Uri = "http://127.0.0.1:$Port/api/assets$path"; Method = $method; UseBasicParsing = $true; TimeoutSec = 10 }
    $arguments.Headers = @{Authorization="Bearer $script:testToken"}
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
    . (Join-Path $PSScriptRoot "Test-AuthHelper.ps1")
    $script:testToken = New-TestAdminToken "http://127.0.0.1:$Port" $database $projectDir
    Check ((Query "SELECT count(*) FROM maintenance.assets WHERE version=0;") -eq '6') 'Migration initializes version on existing seed records'
    $payload = @{code='T14-TEST';name='Original';roomCode='LAB-D';status='ACTIVE';warrantyEndDate='2030-12-31'}
    $created = Request POST '' 201 $payload
    $id = $created.id
    Check ($created.version -eq 0) 'New asset starts at version zero'
    $a = Request GET "/$id" 200
    $b = Request GET "/$id" 200
    $payload.version = $a.version; $payload.name = 'Saved by A'
    $saved = Request PUT "/$id" 200 $payload
    Check ($saved.version -eq 1 -and $saved.name -eq 'Saved by A') 'First tab saves and increments version'
    $payload.version = $b.version; $payload.name = 'Stale B'; $payload.warrantyEndDate = '2040-01-01'
    $null = Request PUT "/$id" 409 $payload
    Check ((Query "SELECT name || '|' || version FROM maintenance.assets WHERE id='$id';") -eq 'Saved by A|1') 'Stale tab receives 409 and SQL retains first save'
    Check ((Query "SELECT end_date FROM maintenance.warranties WHERE asset_id='$id';") -eq '2030-12-31') 'Conflict leaves child warranty unchanged'
    $latest = Request GET "/$id" 200
    $payload.version = $latest.version; $payload.name = 'B after reload'
    $saved = Request PUT "/$id" 200 $payload
    Check ($saved.version -eq 2 -and $saved.name -eq 'B after reload') 'Reloaded tab can save successfully'
    $payload.version = $saved.version
    $invalid = $payload.Clone(); $invalid.Remove('version')
    $null = Request PUT "/$id" 400 $invalid
    $invalid.version = -1
    $null = Request PUT "/$id" 400 $invalid
    $invalid.version = $null
    $null = Request PUT "/$id" 400 $invalid
    Check $true 'Missing, null and negative versions rejected'
    foreach ($field in @('code','name','roomCode','status')) {
        $invalid = $payload.Clone(); $invalid[$field] = '   '
        $null = Request PUT "/$id" 400 $invalid
    }
    Check $true 'All required fields reject blank values'
    $invalid = $payload.Clone(); $invalid.name = 'X' * 151
    $null = Request PUT "/$id" 400 $invalid
    $invalid = $payload.Clone(); $invalid.roomCode = 'NO-ROOM'
    $null = Request PUT "/$id" 400 $invalid
    $invalid = $payload.Clone(); $invalid.code = 'PC-012'
    $null = Request PUT "/$id" 409 $invalid
    Check ((Request GET "/$id" 200).version -eq 2) 'Invalid data and duplicate codes leave version unchanged'
    $null = Request PUT "/$id/warranty" 200 @{vendor='Vendor';endDate='2035-01-01'}
    $null = Request PUT "/$id" 409 $payload
    Check ((Request GET "/$id" 200).warrantyEndDate -eq '2035-01-01') 'Warranty change invalidates stale asset form'
    $payload.version = (Request GET "/$id" 200).version
    # Delay the SQL UPDATE so both HTTP requests read the same version before either commits.
    $null = Query 'CREATE FUNCTION maintenance.s14_delay() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN PERFORM pg_sleep(1); RETURN NEW; END $$; CREATE TRIGGER s14_delay BEFORE UPDATE ON maintenance.assets FOR EACH ROW EXECUTE FUNCTION maintenance.s14_delay();'
    Add-Type -AssemblyName System.Net.Http
    $client = New-Object System.Net.Http.HttpClient
    $client.DefaultRequestHeaders.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", $script:testToken)
    try {
        $payload.name = 'Concurrent A'
        $bodyA = New-Object System.Net.Http.StringContent(($payload | ConvertTo-Json), [Text.Encoding]::UTF8, 'application/json')
        $payload.name = 'Concurrent B'
        $bodyB = New-Object System.Net.Http.StringContent(($payload | ConvertTo-Json), [Text.Encoding]::UTF8, 'application/json')
        $taskA = $client.PutAsync("http://127.0.0.1:$Port/api/assets/$id", $bodyA)
        $taskB = $client.PutAsync("http://127.0.0.1:$Port/api/assets/$id", $bodyB)
        $responseA = $taskA.GetAwaiter().GetResult(); $responseB = $taskB.GetAwaiter().GetResult()
        $statuses = @([int]$responseA.StatusCode, [int]$responseB.StatusCode) | Sort-Object
        Check (($statuses -join ',') -eq '200,409') 'Simultaneous writes produce one 200 and one 409'
        $winner = if ([int]$responseA.StatusCode -eq 200) { 'Concurrent A' } else { 'Concurrent B' }
        $read = Request GET "/$id" 200
        Check ($read.name -eq $winner -and $read.version -eq ($payload.version + 1)) 'Optimistic lock preserves winner and increments once'
    } finally { $client.Dispose() }
    $null = Query 'DROP TRIGGER s14_delay ON maintenance.assets; DROP FUNCTION maintenance.s14_delay();'
    $payload.version = $read.version; $payload.name = $read.name
    $saved = Request PUT "/$id" 200 $payload
    Check ($saved.version -eq ($read.version + 1)) 'Saving unchanged fields still advances revision'
    $null = Request DELETE "/$id" 204
    $null = Request PUT "/$id" 404 $payload
    Check $true 'Deleted asset cannot be edited'
    Check ((Query "SELECT count(*) FROM maintenance.flyway_schema_history WHERE success AND version='6';") -eq '1') 'Flyway V6 applied successfully'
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
