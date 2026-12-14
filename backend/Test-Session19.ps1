param([int]$Port = 18089, [switch]$Browser)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session19_' + [guid]::NewGuid().ToString('N')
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
$mailIds = New-Object System.Collections.Generic.HashSet[string]
$logDir = Join-Path $PSScriptRoot 'target/session19-check'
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
    $email = 's19-' + [guid]::NewGuid().ToString('N') + '@example.com'
    $password = 'Old-' + [guid]::NewGuid().ToString('N')
    $newPassword = 'New-' + [guid]::NewGuid().ToString('N')
    $user = Request POST '/register' 201 @{email=$email;password=$password;fullName='Session 19 test'}
    $id = $user.id
    $jwt = (Request POST '/login' 200 @{email=$email;password=$password}).accessToken
    $known = Request POST '/password-reset/request' 202 @{email=$email}
    $unknown = Request POST '/password-reset/request' 202 @{email=('missing-'+[guid]::NewGuid().ToString('N')+'@example.com')}
    Check ($known.message -eq $unknown.message -and $known.PSObject.Properties.Count -eq $unknown.PSObject.Properties.Count) 'Known and unknown emails receive generic response without token'
    function Read-Link {
        $message = $null
        for ($attempt=0; $attempt -lt 30; $attempt++) {
            $messages = (Invoke-RestMethod 'http://127.0.0.1:8025/api/v1/messages?limit=100').messages
            $message = $messages | Where-Object { (($_.To | ForEach-Object { $_.Address }) -contains $email) -and -not $mailIds.Contains($_.ID) } | Select-Object -First 1
            if ($message) { break }
            Start-Sleep -Milliseconds 200
        }
        if (-not $message) { throw 'Test email not found in Mailpit' }
        $null = $mailIds.Add($message.ID)
        $content = Invoke-RestMethod "http://127.0.0.1:8025/api/v1/message/$($message.ID)"
        if ($content.Text -notmatch 'token=([A-Za-z0-9_-]{43})') { throw 'Reset link missing' }
        return $Matches[1]
    }
    $token = Read-Link
    $digest = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($token))).Replace('-','').ToLower()
    Check ((Query "SELECT token_hash FROM maintenance.password_resets WHERE user_id='$id';") -eq $digest) 'Only SHA256 token hash stored in database'
    Check ((Query "SELECT expires_at>now() AND expires_at<=now()+interval '15 minutes' FROM maintenance.password_resets WHERE user_id='$id';") -eq 't') 'Reset token expires in 15 minutes'
    $null = Request POST '/password-reset/confirm' 400 @{token=$token;password='short'}
    $null = Request POST '/password-reset/confirm' 400 @{token=$token;password=([string][char]0x0111)*40}
    Check ((Query "SELECT count(*) FROM maintenance.password_resets WHERE user_id='$id';") -eq '1') 'Invalid passwords do not consume link'
    $null = Request POST '/password-reset/confirm' 400 @{token=('A'*43);password=$newPassword}
    Check $true 'Forged token rejected'
    $null = Request POST '/password-reset/confirm' 200 @{token=$token;password=$newPassword}
    $null = Request POST '/login' 401 @{email=$email;password=$password}
    $login = Request POST '/login' 200 @{email=$email;password=$newPassword}
    Check ($login.user.id -eq $id) 'New password works and old password is rejected'
    $null = Request GET '/me' 401 $null $jwt
    $null = Request GET '/me' 200 $null $login.accessToken
    Check $true 'Password reset invalidates old JWT; new login works'
    $null = Request POST '/password-reset/confirm' 400 @{token=$token;password=$password}
    Check ((Query "SELECT count(*) FROM maintenance.password_resets WHERE user_id='$id';") -eq '0') 'Consumed link cannot be reused'
    $null = Request POST '/password-reset/request' 202 @{email=$email}
    $expired = Read-Link
    $null = Query "UPDATE maintenance.password_resets SET expires_at=now()-interval '1 second' WHERE user_id='$id';"
    $null = Request POST '/password-reset/confirm' 400 @{token=$expired;password=$password}
    $null = Request POST '/login' 200 @{email=$email;password=$newPassword}
    Check $true 'Expired link rejected without changing password'
    $null = Request POST '/password-reset/request' 202 @{email=$email}
    $previous = Read-Link
    $null = Request POST '/password-reset/request' 202 @{email=$email}
    $latest = Read-Link
    $null = Request POST '/password-reset/confirm' 400 @{token=$previous;password=$password}
    Check ($previous -ne $latest -and (Query "SELECT count(*) FROM maintenance.password_resets WHERE user_id='$id';") -eq '1') 'New request replaces previous link'
    Add-Type -AssemblyName System.Net.Http
    $client = New-Object System.Net.Http.HttpClient
    try {
        $json = @{token=$latest;password=$password} | ConvertTo-Json -Compress
        $a = $client.PostAsync("http://127.0.0.1:$Port/api/auth/password-reset/confirm", (New-Object System.Net.Http.StringContent($json,[Text.Encoding]::UTF8,'application/json')))
        $b = $client.PostAsync("http://127.0.0.1:$Port/api/auth/password-reset/confirm", (New-Object System.Net.Http.StringContent($json,[Text.Encoding]::UTF8,'application/json')))
        $statuses = @([int]$a.Result.StatusCode,[int]$b.Result.StatusCode) | Sort-Object
        Check (($statuses -join ',') -eq '200,400') 'Concurrent token consumption allows exactly one success'
    } finally { $client.Dispose() }
    $null = Request POST '/password-reset/request' 202 @{email=$email}
    $disabled = Read-Link
    $null = Query "UPDATE maintenance.users SET active=false WHERE id='$id';"
    $null = Request POST '/password-reset/confirm' 400 @{token=$disabled;password=$newPassword}
    Check $true 'Disabled account cannot consume reset link'
    Check ((Query "SELECT password_hash FROM maintenance.users WHERE id='$id';") -match '^\$2[aby]\$12\$') 'Password remains BCrypt hashed'
    if ($Browser) {
        $oldApi = $env:TEST_API_URL
        try {
            $env:TEST_API_URL = "http://127.0.0.1:$Port"
            & node (Join-Path $projectDir 'frontend/tests/session19.mjs')
            if ($LASTEXITCODE -ne 0) { throw 'Browser checks failed' }
        } finally { $env:TEST_API_URL = $oldApi }
    }
    Write-Output "SUCCESS: $checks checks passed against isolated PostgreSQL database."
} finally {
    foreach ($mailId in $mailIds) {
        try { Invoke-RestMethod -Method Delete "http://127.0.0.1:8025/api/v1/messages" -ContentType 'application/json' -Body (@{IDs=@($mailId)} | ConvertTo-Json -Compress) | Out-Null } catch { Write-Warning 'Could not clean test email' }
    }
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id; $process.WaitForExit() }
    if ($createdDatabase) {
        & docker compose --project-directory $projectDir exec -T postgres dropdb -U maintenance --force $database
        if ($LASTEXITCODE -ne 0) { Write-Warning "Could not remove test database $database" }
    }
    $env:DB_PASSWORD = $oldPassword
    $env:DB_URL = $oldUrl
    $env:DB_USER = $oldUser
}
