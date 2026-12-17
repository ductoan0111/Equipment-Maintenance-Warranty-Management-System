param([int]$Port = 18098)
$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) { throw "Port $Port is already in use." }
$database = 'session28_' + [guid]::NewGuid().ToString('N')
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
$logDir = Join-Path $PSScriptRoot 'target/session28-check'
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
    Add-Type -AssemblyName System.Net.Http
    $client=New-Object System.Net.Http.HttpClient
    function Parallel-Issue($ticketIds,$bodies,$authTokens){
        $tasks=@();$messages=@()
        for($i=0;$i -lt 2;$i++){
            $msg=New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post,"http://127.0.0.1:$Port/api/tickets/$($ticketIds[$i])/parts")
            $msg.Headers.Authorization=New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer',$authTokens[$i])
            $msg.Content=New-Object System.Net.Http.StringContent(($bodies[$i]|ConvertTo-Json),[Text.Encoding]::UTF8,'application/json')
            $messages+=$msg;$tasks+=$client.SendAsync($msg)
        }
        $results=@()
        foreach($task in $tasks){$r=$task.GetAwaiter().GetResult();$results+=@{status=[int]$r.StatusCode;body=($r.Content.ReadAsStringAsync().GetAwaiter().GetResult()|ConvertFrom-Json)};$r.Dispose()}
        foreach($m in $messages){$m.Dispose()};return $results
    }
    $ram=Request POST '/parts' 201 @{code='RAM28';name='RAM';unit='thanh'} $tokens.admin
    $part=$ram.id
    $null=Request POST "/parts/$part/receipts" 201 @{quantity=2;unitPrice=350000} $tokens.admin
    $tids=@()
    foreach($n in 10,11){
        $asset='30000000-0000-0000-0000-0000000000'+$n
        $t=Request POST '/tickets' 201 @{assetId=$asset;description='Concurrency test';priority='NORMAL'} $tokens.user
        $role=if($n -eq 10){'tech'}else{'other'}
        $null=Request PUT "/tickets/$($t.id)/assignment" 204 @{version=0;assigneeId=$users[$role].id} $tokens.admin
        $null=Request POST "/tickets/$($t.id)/start" 204 @{version=1} $tokens[$role]
        $tids+=$t.id
    }
    $body=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1;note='Same request'}
    $pair=Parallel-Issue @($tids[0],$tids[0]) @($body,$body) @($tokens.tech,$tokens.tech)
    Check ($pair[0].status -eq 201 -and $pair[1].status -eq 201 -and $pair[0].body.id -eq $pair[1].body.id) 'Concurrent same key returns same result'
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '1' -and (Query 'SELECT count(*) FROM maintenance.issue_requests;') -eq '1') 'Concurrent retry decrements once'
    $again=Request POST "/tickets/$($tids[0])/parts" 201 $body $tokens.tech
    Check ($again.movementId -eq $pair[0].body.movementId -and $again.remainingStock -eq 1) 'Sequential replay preserves original response'
    $bad=@{requestId=$body.requestId;partId=$part;quantity=2;note='Same request'}
    $null=Request POST "/tickets/$($tids[0])/parts" 409 $bad $tokens.tech
    $null=Request POST "/tickets/$($tids[0])/parts" 403 $body $tokens.other
    $null=Request POST "/tickets/$($tids[0])/parts" 400 @{partId=$part;quantity=1} $tokens.tech
    Check $true 'Changed payload outsider and missing key rejected'
    $b1=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1}
    $b2=@{requestId=[guid]::NewGuid().ToString();partId=$part;quantity=1}
    $pair=Parallel-Issue $tids @($b1,$b2) @($tokens.tech,$tokens.other)
    Check (($pair.status|Sort-Object) -join ',' -eq '201,409') 'Two technicians competing for last RAM have one winner'
    Check ((Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '0' -and (Query "SELECT count(*) FROM maintenance.stock_movements WHERE movement_type='OUT';") -eq '2' -and (Query 'SELECT count(*) FROM maintenance.part_replacements;') -eq '2' -and (Query 'SELECT count(*) FROM maintenance.issue_requests;') -eq '2') 'No negative stock or partial losing transaction'
    $null=Request POST "/tickets/$($tids[0])/restore" 204 @{version=2;resolution='Done'} $tokens.tech
    $replay=Request POST "/tickets/$($tids[0])/parts" 201 $body $tokens.tech
    Check ($replay.remainingStock -eq 1 -and (Query "SELECT stock FROM maintenance.parts WHERE id='$part';") -eq '0') 'Replay after restoration does not change current stock'
    $client.Dispose()
    Write-Output "SUCCESS: $checks session28 checks passed."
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
