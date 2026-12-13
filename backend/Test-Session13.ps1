param([int]$Port = 18083)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session13_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session13-check'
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
    # Exercise V4 against pre-existing data in a separate schema before Flyway's fresh install.
    $v1 = Get-Content -Raw (Join-Path $PSScriptRoot 'src/main/resources/db/migration/V1__create_users_rooms_assets.sql')
    $v3 = Get-Content -Raw (Join-Path $PSScriptRoot 'src/main/resources/db/migration/V3__asset_soft_delete.sql')
    $v4 = Get-Content -Raw (Join-Path $PSScriptRoot 'src/main/resources/db/migration/V4__warranty_profiles.sql')
    $migrationProbe = "CREATE SCHEMA migration_probe; SET search_path TO migration_probe; $v1 $v3"
    $migrationProbe += "INSERT INTO users VALUES ('10000000-0000-0000-0000-000000000001','probe','Probe','ADMIN',true);"
    $migrationProbe += "INSERT INTO rooms VALUES ('20000000-0000-0000-0000-000000000001','P','Probe','10000000-0000-0000-0000-000000000001');"
    $migrationProbe += "INSERT INTO assets(id,code,name,room_id,warranty_end_date,deleted_at) VALUES ('30000000-0000-0000-0000-000000000001','OLD','Old asset','20000000-0000-0000-0000-000000000001','2027-01-15',now()); $v4"
    $migrationProbe | & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d $database -v ON_ERROR_STOP=1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Migration probe failed.' }
    Check ((Query "SELECT count(*) FROM migration_probe.warranties WHERE end_date='2027-01-15' AND asset_id='30000000-0000-0000-0000-000000000001';") -eq '1') 'V4 preserves existing date even on soft-deleted asset'
    $null = Query 'DROP SCHEMA migration_probe CASCADE;'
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
    $pc = '30000000-0000-0000-0000-000000000012'
    $demo = Request GET "/$pc/warranty" 200
    Check ($demo.hasProfile -and $demo.endDate -eq '2030-12-31' -and $demo.referenceNumber -eq 'DEMO-PC012') 'PC-012 has a labeled demo source and expiry'
    $payload = @{code='T13-TEST';name='Warranty test';roomCode='LAB-D';status='ACTIVE'}
    $asset = Request POST '' 201 $payload
    $id = $asset.id
    $unknown = Request GET "/$id/warranty" 200
    Check (-not $unknown.hasProfile -and $unknown.status -eq 'UNKNOWN') 'No profile is UNKNOWN'
    $today = $unknown.evaluatedOn
    $expectedToday = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTime]::UtcNow, 'SE Asia Standard Time').ToString('yyyy-MM-dd')
    Check ($today -eq $expectedToday) 'Evaluation date follows Vietnam timezone'
    $profile = @{vendor=' Demo vendor ';referenceNumber=' REF-13 ';endDate=$today}
    $saved = Request PUT "/$id/warranty" 200 $profile
    Check ($saved.status -eq 'ACTIVE' -and $saved.vendor -eq 'Demo vendor' -and $saved.referenceNumber -eq 'REF-13') 'Expiry today remains ACTIVE and fields are trimmed'
    $read = Request GET "/$id/warranty" 200
    Check ($read.endDate -eq $today -and $read.hasProfile) 'Profile persisted and read back'
    $profile.endDate = ([datetime]::Parse($today)).AddDays(-1).ToString('yyyy-MM-dd')
    $expired = Request PUT "/$id/warranty" 200 $profile
    Check ($expired.status -eq 'EXPIRED') 'Expiry yesterday is EXPIRED'
    $profile.endDate = ([datetime]::Parse($today)).AddDays(1).ToString('yyyy-MM-dd')
    $future = Request PUT "/$id/warranty" 200 $profile
    Check ($future.status -eq 'ACTIVE') 'Expiry tomorrow is ACTIVE'
    $profile.endDate = $null
    $partial = Request PUT "/$id/warranty" 200 $profile
    Check ($partial.hasProfile -and $partial.status -eq 'UNKNOWN' -and $null -eq $partial.endDate) 'Profile without date is UNKNOWN'
    Check ((Query "SELECT count(*) FROM maintenance.warranties WHERE asset_id='$id';") -eq '1') 'Repeated save updates one profile per asset'
    $invalid = $profile.Clone(); $invalid.vendor = '   '
    $null = Request PUT "/$id/warranty" 400 $invalid
    $invalid.vendor = 'X' * 151
    $null = Request PUT "/$id/warranty" 400 $invalid
    $invalid.vendor = 'Valid'; $invalid.referenceNumber = 'X' * 101
    $null = Request PUT "/$id/warranty" 400 $invalid
    $invalid.referenceNumber = 'Valid'; $invalid.endDate = '2026-99-99'
    $null = Request PUT "/$id/warranty" 400 $invalid
    Check $true 'Blank vendor, length limits and malformed dates rejected'
    $read = Request GET "/$id/warranty" 200
    Check ($read.vendor -eq 'Demo vendor' -and $null -eq $read.endDate) 'Invalid updates preserve saved profile'
    $payload.version = (Request GET "/$id" 200).version
    $payload.warrantyEndDate = $today
    $null = Request PUT "/$id" 200 $payload
    $read = Request GET "/$id/warranty" 200
    Check ($read.endDate -eq $today -and $read.vendor -eq 'Demo vendor') 'Legacy asset DTO updates the canonical date without losing source'
    $list = Request GET '?code=T13-TEST' 200
    Check ($list.items[0].warrantyEndDate -eq $today) 'List DTO reads the warranty table date'
    $missing = [guid]::NewGuid().ToString()
    $null = Request GET "/$missing/warranty" 404
    $null = Request PUT "/$missing/warranty" 404 $profile
    Check $true 'Unknown asset returns 404'
    $null = Request DELETE "/$id" 204
    $null = Request GET "/$id/warranty" 404
    $null = Request PUT "/$id/warranty" 404 $profile
    Check ((Query "SELECT count(*) FROM maintenance.warranties WHERE asset_id='$id';") -eq '1') 'Soft delete hides API access but retains warranty record'
    Check ((Query "SELECT count(*) FROM maintenance.flyway_schema_history WHERE success AND version IN ('4','5');") -eq '2') 'Warranty migrations applied'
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
