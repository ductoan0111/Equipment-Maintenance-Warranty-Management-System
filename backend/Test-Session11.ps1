param([int]$Port = 18081)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session11_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session11-check'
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
    $initial = Request GET '' 200
    Check (@($initial.items).Count -eq 6) 'Original six assets remain visible'
    $payload = @{ code=' TEST-011 '; name=' Session 11 device '; roomCode=' LAB-D '; status='ACTIVE'; serialNumber='S11-001'; warrantyEndDate='2027-12-31' }
    $created = Request POST '' 201 $payload
    $id = $created.id
    Check ($created.code -eq 'TEST-011' -and $created.name -eq 'Session 11 device' -and $created.roomCode -eq 'LAB-D') 'Create 201, trim input, room resolved'
    Check ($created.serialNumber -eq 'S11-001' -and $created.warrantyEndDate -eq '2027-12-31') 'Optional fields round-trip'
    $null = Request POST '' 409 $payload
    Check $true 'Duplicate code returns 409'
    foreach ($field in @('code','name','roomCode','status')) {
        $invalid = $payload.Clone(); $invalid.code = 'INVALID-011'; $invalid[$field] = '   '
        $null = Request POST '' 400 $invalid
        Check $true "Blank $field rejected"
    }
    $invalid = $payload.Clone(); $invalid.code = 'INVALID-011'; $invalid.Remove('roomCode')
    $null = Request POST '' 400 $invalid
    Check $true 'Missing room rejected'
    $invalid.roomCode = 'NO-SUCH-ROOM'
    $null = Request POST '' 400 $invalid
    Check $true 'Unknown room rejected'
    $invalid.roomCode = 'LAB-A'; $invalid.status = 'INVALID'
    $null = Request POST '' 400 $invalid
    Check $true 'Invalid status rejected'
    $invalid.status = 'ACTIVE'; $invalid.code = 'X' * 31
    $null = Request POST '' 400 $invalid
    Check $true 'Overlong code rejected'
    $invalid.code = 'INVALID-011'; $invalid.warrantyEndDate = 'not-a-date'
    $null = Request POST '' 400 $invalid
    Check $true 'Malformed date rejected'
    $payload.code = 'TEST-011'; $payload.name = 'Updated device'; $payload.roomCode = 'LAB-B'; $payload.status = 'MAINTENANCE'
    $payload.version = $created.version
    $updated = Request PUT "/$id" 200 $payload
    Check ($updated.id -eq $id -and $updated.roomCode -eq 'LAB-B' -and $updated.name -eq 'Updated device' -and $updated.status -eq 'MAINTENANCE') 'Update preserves ID and changes values'
    $payload.version = $updated.version
    $payload.code = 'PC-012'
    $null = Request PUT "/$id" 409 $payload
    $saved = Request GET "/$id" 200
    Check ($saved.code -eq 'TEST-011' -and $saved.name -eq 'Updated device') 'Conflicting update rejected without changing record'
    $payload.code = 'TEST-011'; $payload.roomCode = 'NO-SUCH-ROOM'
    $null = Request PUT "/$id" 400 $payload
    $saved = Request GET "/$id" 200
    Check ($saved.roomCode -eq 'LAB-B') 'Invalid room update leaves original values intact'
    # A referencing row proves that soft delete preserves history/FK relationships.
    $null = Query "CREATE TABLE maintenance.session11_history (asset_id uuid REFERENCES maintenance.assets(id), note text); INSERT INTO maintenance.session11_history VALUES ('$id','existing history');"
    $null = Request DELETE "/$id" 204
    $after = Request GET '' 200
    Check (@($after.items).Count -eq 6 -and @($after.items | Where-Object id -eq $id).Count -eq 0) 'Soft-deleted asset hidden from active list'
    Check ((Query "SELECT count(*) FROM maintenance.assets WHERE id='$id' AND deleted_at IS NOT NULL AND name='Updated device';") -eq '1') 'Row and deletion timestamp retained in PostgreSQL'
    Check ((Query "SELECT count(*) FROM maintenance.session11_history h JOIN maintenance.assets a ON a.id=h.asset_id WHERE a.id='$id';") -eq '1') 'Existing history link survives deletion'
    $payload.roomCode = 'LAB-A'
    $null = Request POST '' 409 $payload
    Check $true 'Deleted code remains reserved'
    $null = Request GET "/$id" 404
    $null = Request PUT "/$id" 404 $payload
    $null = Request DELETE "/$id" 404
    Check $true 'Deleted asset cannot be read, edited or deleted again'
    $missing = [guid]::NewGuid().ToString()
    $null = Request GET "/$missing" 404
    $null = Request PUT "/$missing" 404 $payload
    $null = Request DELETE "/$missing" 404
    Check $true 'Unknown asset returns 404'
    $null = Request GET '/not-a-uuid' 400
    Check $true 'Malformed UUID returns 400'
    Check ((Query "SELECT count(*) FROM maintenance.flyway_schema_history WHERE success AND version='3';") -eq '1') 'Flyway V3 applied'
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
