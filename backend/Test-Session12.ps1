param([int]$Port = 18082)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session12_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session12-check'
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
    $first = Request GET '?page=0&size=2&sort=code,asc' 200
    $second = Request GET '?page=1&size=2&sort=code,asc' 200
    $third = Request GET '?page=2&size=2&sort=code,asc' 200
    Check ($first.page -eq 0 -and $first.size -eq 2 -and $first.totalElements -eq 6 -and $first.totalPages -eq 3) 'Pagination metadata counts all matching rows'
    $ids = @($first.items.id) + @($second.items.id) + @($third.items.id)
    Check ($ids.Count -eq 6 -and @($ids | Select-Object -Unique).Count -eq 6) 'Three consecutive pages contain six distinct IDs'
    Check (($first.items.code -join ',') -eq 'PC-010,PC-011' -and ($second.items.code -join ',') -eq 'PC-012,PC-013') 'Code ascending pages are ordered correctly'
    $descending = Request GET '?page=0&size=2&sort=code,desc' 200
    Check (($descending.items.code -join ',') -eq 'PC-015,PC-014') 'Descending sort works'
    $found = Request GET '?code=%20pc-012%20&size=1' 200
    Check ($found.totalElements -eq 1 -and $found.items[0].code -eq 'PC-012') 'Code search ignores case and outer spaces'
    $partial = Request GET '?code=01&size=2' 200
    Check ($partial.totalElements -eq 6 -and @($partial.items).Count -eq 2) 'Partial code search is paginated'
    $room = Request GET '?room=LAB-B&status=ACTIVE' 200
    Check ($room.totalElements -eq 1 -and $room.items[0].code -eq 'PC-014') 'Room and status filters combine'
    $combined = Request GET '?code=PC-012&room=LAB-B' 200
    Check ($combined.totalElements -eq 0 -and $combined.totalPages -eq 0 -and @($combined.items).Count -eq 0) 'Conflicting filters return empty results'
    $emptyRoom = Request GET '?room=LAB-D' 200
    Check ($emptyRoom.totalElements -eq 0) 'Empty room returns zero matches'
    $pastEnd = Request GET '?page=999&size=2' 200
    Check ($pastEnd.totalElements -eq 6 -and @($pastEnd.items).Count -eq 0) 'Page past end is empty and retains total'
    foreach ($sort in @('name,asc','name,desc','roomCode,asc','roomCode,desc','status,asc','status,desc')) {
        $whole = Request GET ("?size=100&sort=$sort") 200
        $paged = @()
        for ($page = 0; $page -lt 3; $page++) {
            $part = Request GET ("?size=2&page=$page&sort=$sort") 200
            $paged += @($part.items.id)
        }
        Check (($paged -join ',') -eq ($whole.items.id -join ',') -and @($paged | Select-Object -Unique).Count -eq 6) "Stable ordering with ties: $sort"
    }
    foreach ($query in @('?page=-1','?size=0','?size=101','?page=abc','?page=2147483647&size=100','?sort=deletedAt,desc','?sort=code,sideways','?sort=code,asc,id','?status=INVALID')) {
        $null = Request GET $query 400
        Check $true "Invalid query rejected: $query"
    }
    $payload = @{code='T12_%'; name='Literal wildcard test'; roomCode='LAB-D'; status='ACTIVE'}
    $created = Request POST '' 201 $payload
    $escaped = Request GET '?code=%25' 200
    Check ($escaped.totalElements -eq 1 -and $escaped.items[0].id -eq $created.id) 'Percent is literal, not a SQL wildcard'
    $escaped = Request GET '?code=_' 200
    Check ($escaped.totalElements -eq 1 -and $escaped.items[0].id -eq $created.id) 'Underscore is literal, not a SQL wildcard'
    $null = Request DELETE ("/" + $created.id) 204
    $deleted = Request GET '?code=T12&room=LAB-D' 200
    Check ($deleted.totalElements -eq 0) 'Soft-deleted row excluded from filtered totals'
    $allRooms = Invoke-RestMethod "http://127.0.0.1:$Port/api/rooms" -Headers @{Authorization="Bearer $script:testToken"}
    Check (@($allRooms).Count -eq 4 -and @($allRooms | Where-Object code -eq 'LAB-D').Count -eq 1) 'Room options include rooms with no active assets'
    $sqlIds = Query "SELECT string_agg(id::text, ',' ORDER BY code, id) FROM maintenance.assets WHERE deleted_at IS NULL;"
    $all = Request GET '?size=100' 200
    Check (($all.items.id -join ',') -eq $sqlIds) 'API IDs and order match PostgreSQL'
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
