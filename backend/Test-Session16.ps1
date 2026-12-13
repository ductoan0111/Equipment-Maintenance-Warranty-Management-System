param([int]$Port = 18086)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session16_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session16-check'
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
    $arguments = @{ Uri = "http://127.0.0.1:$Port/api/auth$path"; Method = $method; UseBasicParsing = $true; TimeoutSec = 10 }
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
    Check ((Query "SELECT count(*) FROM maintenance.users WHERE username='admin_demo' AND email IS NULL AND password_hash IS NULL;") -eq '1') 'Legacy admin retained without default credentials'
    Check ((Query 'SELECT count(*) FROM maintenance.assets;') -eq '6') 'Migration preserves catalog seeds'
    $password = 'Test-Only-' + [guid]::NewGuid().ToString('N')
    $payload = @{email='  Test.User@Example.COM  ';password=$password;fullName=' Test User ';role='ADMIN';active=$false}
    $registered = Request POST '/register' 201 $payload
    $id = $registered.id
    Check ($registered.role -eq 'USER' -and $registered.email -eq 'test.user@example.com' -and $registered.fullName -eq 'Test User') 'Public registration normalizes email and forces USER despite ADMIN input'
    Check (-not ($registered.PSObject.Properties.Name -contains 'password') -and -not ($registered.PSObject.Properties.Name -contains 'passwordHash')) 'Registration never returns credentials'
    $hash = Query "SELECT password_hash FROM maintenance.users WHERE id='$id';"
    Check ($hash -match '^\$2[aby]\$12\$' -and $hash -ne $password) 'Database stores BCrypt cost 12 hash, not plaintext'
    $null = Request POST '/register' 409 $payload
    $payload.email = 'test.user@example.com'
    $null = Request POST '/register' 409 $payload
    Check ((Query "SELECT count(*) FROM maintenance.users WHERE email='test.user@example.com';") -eq '1') 'Duplicate email ignores case and spaces'
    foreach ($bad in @('invalid', '', '   ')) {
        $invalid=$payload.Clone();$invalid.email=$bad
        $null=Request POST '/register' 400 $invalid
    }
    $invalid=$payload.Clone();$invalid.email='new@example.com';$invalid.password='short'
    $null=Request POST '/register' 400 $invalid
    $invalid.password='X'*73
    $null=Request POST '/register' 400 $invalid
    $invalid.password=([string][char]0x0111)*40
    $null=Request POST '/register' 400 $invalid
    $invalid.password=$password;$invalid.fullName='   '
    $null=Request POST '/register' 400 $invalid
    Check $true 'Invalid email, blank name, short/long and over-72-byte passwords rejected'
    $login=Request POST '/login' 200 @{email=' TEST.USER@example.com ';password=$password}
    Check ($login.tokenType -eq 'Bearer' -and $login.expiresIn -eq 900 -and $login.user.role -eq 'USER' -and $login.accessToken.Split('.').Count -eq 3) 'Login returns signed JWT with 15 minute lifetime'
    $me=Request GET '/me' 200 $null $login.accessToken
    Check ($me.id -eq $id -and $me.email -eq 'test.user@example.com' -and $me.role -eq 'USER') 'Valid token authenticates /me'
    $null=Request POST '/login' 401 @{email='test.user@example.com';password='WrongPassword123'}
    $null=Request POST '/login' 401 @{email='missing@example.com';password=$password}
    Check $true 'Wrong password and unknown account return 401'
    $null=Request GET '/me' 401
    $null=Request GET '/me' 401 $null 'not-a-jwt'
    $parts=$login.accessToken.Split('.')
    $parts[2]= $(if($parts[2].StartsWith('A')){'B'}else{'A'}) + $parts[2].Substring(1)
    $null=Request GET '/me' 401 $null ($parts -join '.')
    Check $true 'Missing, malformed and tampered tokens return 401'
    $null=Query "UPDATE maintenance.users SET active=false WHERE id='$id';"
    $null=Request POST '/login' 401 @{email='test.user@example.com';password=$password}
    $null=Request GET '/me' 401 $null $login.accessToken
    Check $true 'Disabled account cannot login or use /me'
    $null=Query "UPDATE maintenance.users SET active=true,role='TECH' WHERE id='$id';"
    $tech=Request POST '/login' 200 @{email='test.user@example.com';password=$password}
    Check ($tech.user.role -eq 'TECH') 'Login uses TECH role stored in database'
    $null=Query "UPDATE maintenance.users SET role='ADMIN' WHERE id='$id';"
    $admin=Request POST '/login' 200 @{email='test.user@example.com';password=$password}
    Check ($admin.user.role -eq 'ADMIN') 'Login uses ADMIN role stored in database'
    Check ((Query "SELECT count(*) FROM maintenance.flyway_schema_history WHERE success AND version='7';") -eq '1') 'V7 applied successfully'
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
