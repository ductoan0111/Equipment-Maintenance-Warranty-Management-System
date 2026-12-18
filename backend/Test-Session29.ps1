param([int]$Port = 18099)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session29_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session29-check'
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


    $password='S24-'+[guid]::NewGuid().ToString('N')
    $users=@{};$tokens=@{}
    foreach($role in @('admin','tech','other','user')){
        $input=@{email="$role-24@example.com";password=$password;fullName="Session24 $role"}
        $users[$role]=Request POST '/auth/register' 201 $input
        $dbRole=if($role -eq 'admin'){'ADMIN'}elseif($role -in @('tech','other')){'TECH'}else{'USER'}
        $null=Query "UPDATE maintenance.users SET role='$dbRole' WHERE id='$($users[$role].id)';"
        $tokens[$role]=(Request POST '/auth/login' 200 $input).accessToken
    }
    $ram=Request POST '/parts' 201 @{code='RAM29';name='RAM';unit='thanh'} $tokens.admin
    $part=$ram.id
    $null=Request POST "/parts/$part/receipts" 201 @{quantity=5;unitPrice=100000} $tokens.admin
    $asset='30000000-0000-0000-0000-000000000010'
    $tids=@()
    foreach($n in 1,2){
        $t=Request POST '/tickets' 201 @{assetId=$asset;description="Repair $n";priority='NORMAL'} $tokens.user
        $tids+=$t.id
        $null=Request PUT "/tickets/$($t.id)/assignment" 204 @{version=0;assigneeId=$users.tech.id} $tokens.admin
        $null=Request POST "/tickets/$($t.id)/start" 204 @{version=1} $tokens.tech
        if($n -eq 2){$null=Request POST "/parts/$part/receipts" 201 @{quantity=1;unitPrice=200000} $tokens.admin}
        $body=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=$n;note="Replace $n"}
        $issued=Request POST "/tickets/$($t.id)/parts" 201 $body $tokens.tech
        $replay=Request POST "/tickets/$($t.id)/parts" 201 $body $tokens.tech
        Check ($issued.id -eq $replay.id) "Ticket $n replay creates no duplicate"
        $null=Request POST "/tickets/$($t.id)/restore" 204 @{version=2;resolution='Done'} $tokens.tech
        $null=Request POST "/tickets/$($t.id)/close" 204 @{version=3} $tokens.user
    }
    $costs=Request GET "/tickets/$($tids[1])/parts/asset-costs" 200 $null $tokens.tech
    Check ($costs.items.Count -eq 2 -and $costs.totalCost -eq 500000) 'Same asset two repairs total 500000'
    Check ($costs.items[0].unit_price -eq 100000 -and $costs.items[1].unit_price -eq 200000 -and $costs.items[1].line_total -eq 400000) 'Historical issue prices preserved'
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '3') 'Stock equals six received minus three issued'
    $all=Request GET "/tickets/$($tids[0])/parts/asset-costs" 200 $null $tokens.admin
    Check ($all.scope -eq 'ALL' -and $all.items.Count -eq 2) 'Admin sees complete asset history'
    $null=Request GET "/tickets/$($tids[0])/parts/asset-costs" 403 $null $tokens.other
    $null=Request GET "/tickets/$($tids[0])/parts/asset-costs" 403 $null $tokens.user
    $null=Request GET "/tickets/$([guid]::NewGuid())/parts/asset-costs" 404 $null $tokens.admin
    Check $true 'Unassigned TECH USER and missing ticket rejected'
    $null=Query "UPDATE maintenance.tickets SET assignee_id='$($users.other.id)' WHERE id='$($tids[0])';"
    $limited=Request GET "/tickets/$($tids[1])/parts/asset-costs" 200 $null $tokens.tech
    Check ($limited.scope -eq 'ASSIGNED' -and $limited.items.Count -eq 1 -and $limited.totalCost -eq 400000) 'TECH costs exclude tickets assigned to others'
    Write-Output "SUCCESS: $checks session29 checks passed."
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
