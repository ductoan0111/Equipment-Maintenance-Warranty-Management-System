param([Parameter(Mandatory=$true)][PSCredential]$Credential)
$ErrorActionPreference = 'Stop'
$savedConsoleEncoding = [Console]::OutputEncoding
$savedOutputEncoding = $OutputEncoding
$projectDir = Split-Path $PSScriptRoot -Parent
$jar = Join-Path $PSScriptRoot 'target/equipment-maintenance-0.0.1-SNAPSHOT.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'Run mvnw.cmd package first.' }
$settings = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $projectDir '.env')) {
    if ($line -match '^(POSTGRES_PASSWORD|POSTGRES_PORT)=(.*)$') { $settings[$Matches[1]] = $Matches[2].Trim() }
}
$dbPort = if ($settings['POSTGRES_PORT']) { $settings['POSTGRES_PORT'] } else { '5432' }
$oldPassword = $env:DB_PASSWORD
$oldUrl = $env:DB_URL
$process = $null
$logDir = Join-Path $PSScriptRoot 'target/session9-check'
New-Item -ItemType Directory -Force $logDir | Out-Null
function Query([string]$sql) {
    $result = & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1 -Atc $sql
    if ($LASTEXITCODE -ne 0) { throw 'SQL verification failed.' }
    return ($result -join "`n").Trim()
}
try {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $OutputEncoding = [Console]::OutputEncoding
    $env:DB_PASSWORD = $settings['POSTGRES_PASSWORD']
    $env:DB_URL = "jdbc:postgresql://localhost:$dbPort/maintenance_dev"
    $snapshot = $null
    for ($round = 1; $round -le 1; $round++) {
        $out = Join-Path $logDir "run-$round.log"
        $err = Join-Path $logDir "run-$round.err.log"
        $process = Start-Process -FilePath (Get-Command java).Source -ArgumentList @('-jar', ('"' + $jar + '"'), '--spring.profiles.active=dev', '--server.port=18080') -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        $ready = $false
        for ($attempt = 0; $attempt -lt 45; $attempt++) {
            if ($process.HasExited) { throw "Backend failed. Read $out and $err" }
            if ((Test-Path $out) -and (Select-String -Path $out -Pattern 'Started EquipmentMaintenanceApplication' -Quiet)) { $ready = $true; break }
            Start-Sleep -Seconds 1
        }
        if (-not $ready) { throw 'Backend startup timed out.' }
        $loginBody = @{email=$Credential.UserName;password=$Credential.GetNetworkCredential().Password} | ConvertTo-Json
        $token = (Invoke-RestMethod 'http://127.0.0.1:18080/api/auth/login' -Method Post -ContentType 'application/json' -Body $loginBody).accessToken
        $authHeader = @{Authorization="Bearer $token"}
        $response = Invoke-WebRequest 'http://127.0.0.1:18080/api/assets' -UseBasicParsing -Headers $authHeader
        if ($response.StatusCode -ne 200) { throw 'Expected HTTP 200' }
        # JSON is UTF-8 even when its Content-Type omits charset (Windows PowerShell 5.1).
        $body = [Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray()) | ConvertFrom-Json
        # Session 12 paginates this endpoint; compare SQL against all returned pages.
        $allItems = @($body.items)
        for ($page = 1; $page -lt $body.totalPages; $page++) {
            $next = Invoke-RestMethod "http://127.0.0.1:18080/api/assets?page=$page" -Headers $authHeader
            $allItems += @($next.items)
        }
        $body.items = $allItems
        $expected = Query "SELECT coalesce(json_agg(x ORDER BY x.code), '[]'::json) FROM (SELECT a.id, a.code, a.name, r.code AS room_code, r.name AS room_name, a.status, w.end_date AS warranty_end_date FROM maintenance.assets a JOIN maintenance.rooms r ON r.id=a.room_id LEFT JOIN maintenance.warranties w ON w.asset_id=a.id WHERE a.deleted_at IS NULL) x;" | ConvertFrom-Json
        if (@($body.items).Count -ne @($expected).Count) { throw 'API/SQL count mismatch' }
        for ($i=0; $i -lt @($expected).Count; $i++) {
            $actual = $body.items[$i]; $row = $expected[$i]
            if ($actual.id -ne $row.id -or $actual.code -ne $row.code -or $actual.name -ne $row.name -or $actual.roomCode -ne $row.room_code -or $actual.roomName -ne $row.room_name -or $actual.status -ne $row.status -or $actual.warrantyEndDate -ne $row.warranty_end_date) { throw 'API/SQL field mismatch' }
        }
        $pc = @($body.items | Where-Object code -eq 'PC-012')
        if ($pc.Count -ne 1 -or $pc[0].roomCode -ne 'LAB-A') { throw 'Expected PC-012 in LAB-A' }
        $body | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $logDir 'assets-response.json') -Encoding UTF8
        Write-Output "PASS: HTTP 200; $(@($expected).Count) API items match SQL; PC-012 belongs to LAB-A."
        Stop-Process -Id $process.Id
        $process.WaitForExit()
        $process = $null
    }

} finally {
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id }
    $env:DB_PASSWORD = $oldPassword
    $env:DB_URL = $oldUrl
    [Console]::OutputEncoding = $savedConsoleEncoding
    $OutputEncoding = $savedOutputEncoding
}
