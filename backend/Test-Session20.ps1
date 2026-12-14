param([int]$Port = 18090, [string]$NewmanPath = "newman")
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session20_' + [guid]::NewGuid().ToString('N')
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
$envFile = Join-Path ([IO.Path]::GetTempPath()) ('session20-'+[guid]::NewGuid().ToString('N')+'.json')
$logDir = Join-Path $PSScriptRoot 'target/session20-check'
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
    $specPath = Join-Path $logDir 'openapi.json'
    Invoke-WebRequest "http://127.0.0.1:$Port/v3/api-docs" -UseBasicParsing -OutFile $specPath
    $spec = Get-Content -LiteralPath $specPath -Encoding UTF8 -Raw | ConvertFrom-Json
    $operations = @($spec.paths.PSObject.Properties | ForEach-Object { $_.Value.PSObject.Properties })
    Check ($operations.Count -ge 13) 'OpenAPI retains the original 13 operations (later sessions may add endpoints)'
    Check ($spec.components.securitySchemes.bearerAuth.scheme -eq 'bearer') 'Bearer security scheme available'
    Check ($spec.paths.'/api/auth/login'.post.security.Count -eq 0 -and ($spec.paths.'/api/assets'.get.security[0].PSObject.Properties.Name -contains 'bearerAuth')) 'Public auth and protected catalog documented'
    Check ($spec.paths.'/api/assets'.post.responses.'201' -and $spec.paths.'/api/auth/password-reset/request'.post.responses.'202' -and $spec.paths.'/api/assets/{id}'.delete.responses.'204') 'Creation, acceptance and deletion response codes documented'
    Check ($spec.paths.'/api/assets/{id}'.put.responses.'409' -and $spec.paths.'/api/assets/{id}'.put.description -match 'version') 'Optimistic locking documented'
    $ui = Invoke-WebRequest "http://127.0.0.1:$Port/swagger-ui/index.html" -UseBasicParsing
    Check ($ui.StatusCode -eq 200 -and $ui.Content -match 'swagger-ui') 'Swagger UI HTML served'
    $null=Request GET '/me' 401
    Check $true 'Documentation does not expose protected account endpoint'
    $vars = @(@{key='baseUrl';value="http://127.0.0.1:$Port"}, @{key='managedRoom';value='LAB-A'}, @{key='outsideRoom';value='LAB-B'})
    foreach ($role in @('admin','tech','user')) {
        $email="s20-$role-$([guid]::NewGuid().ToString('N'))@example.com"
        $password='S20-'+[guid]::NewGuid().ToString('N')
        $account=Request POST '/register' 201 @{email=$email;password=$password;fullName="Session 20 $role"}
        $id=$account.id
        $null=Query "UPDATE maintenance.users SET role='$($role.ToUpper())' WHERE id='$id';"
        if($role -eq 'tech'){$null=Query "UPDATE maintenance.rooms SET manager_id='$id' WHERE code='LAB-A';"}
        $vars+=@{key="${role}Email";value=$email}
        $vars+=@{key="${role}Password";value=$password}
    }
    @{name='Isolated Session20';values=$vars} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $envFile -Encoding UTF8
    & $NewmanPath run (Join-Path $projectDir 'docs/postman/Session20.postman_collection.json') -e $envFile --reporters cli --reporter-cli-no-console --reporter-cli-no-failures
    if ($LASTEXITCODE -ne 0) { throw 'Collection failed; no secret-bearing reporter export was produced.' }
    Check ((Query "SELECT count(*) FROM maintenance.assets WHERE code LIKE 'S20%' AND deleted_at IS NOT NULL;") -eq '1') 'Collection creates and soft-deletes its demo asset'
    $raw = Get-Content -LiteralPath $specPath -Encoding UTF8 -Raw
    foreach ($match in [regex]::Matches($raw, '#/components/schemas/([^"\s]+)')) {
        if (-not ($spec.components.schemas.PSObject.Properties.Name -contains $match.Groups[1].Value)) { throw "Unresolved schema reference" }
    }
    Check $true 'All OpenAPI schema references resolve'
    Check ($spec.paths.'/api/auth/login'.post.summary -eq 'Đăng nhập lấy JWT') 'Vietnamese descriptions preserved as UTF-8'

    Write-Output "SUCCESS: $checks checks passed against isolated PostgreSQL database."
} finally {
    if (Test-Path -LiteralPath $envFile) { Remove-Item -LiteralPath $envFile }
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id; $process.WaitForExit() }
    if ($createdDatabase) {
        & docker compose --project-directory $projectDir exec -T postgres dropdb -U maintenance --force $database
        if ($LASTEXITCODE -ne 0) { Write-Warning "Could not remove test database $database" }
    }
    $env:DB_PASSWORD = $oldPassword
    $env:DB_URL = $oldUrl
    $env:DB_USER = $oldUser
}
