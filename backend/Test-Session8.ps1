$ErrorActionPreference = 'Stop'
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
$logDir = Join-Path $PSScriptRoot 'target/session8-check'
New-Item -ItemType Directory -Force $logDir | Out-Null
function Query([string]$sql) {
    $result = & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1 -Atc $sql
    if ($LASTEXITCODE -ne 0) { throw 'SQL verification failed.' }
    return ($result -join "`n").Trim()
}
try {
    $env:DB_PASSWORD = $settings['POSTGRES_PASSWORD']
    $env:DB_URL = "jdbc:postgresql://localhost:$dbPort/maintenance_dev"
    $snapshot = $null
    for ($round = 1; $round -le 2; $round++) {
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
        $migrations = Query "SELECT count(*) FROM maintenance.flyway_schema_history WHERE success AND version IN ('1','2');"
        if ($migrations -ne '2') { throw 'Expected V1 and V2 migrations.' }
        $asset = Query "SELECT a.code || ':' || r.code FROM maintenance.assets a JOIN maintenance.rooms r ON r.id=a.room_id WHERE a.code='PC-012';"
        if ($asset -ne 'PC-012:LAB-A') { throw 'PC-012 seed verification failed.' }
        $current = Query "SELECT string_agg(id::text || ':' || code || ':' || name || ':' || coalesce(serial_number,''), ',' ORDER BY code) FROM maintenance.assets;"
        if ($round -eq 1) { $snapshot = $current }
        elseif ($current -ne $snapshot) { throw 'Assets changed after restart.' }
        Write-Output "PASS round ${round}: startup, V1/V2, PC-012 in LAB-A"
        Stop-Process -Id $process.Id
        $process.WaitForExit()
        $process = $null
    }
    Write-Output 'PASS: identical assets after restarting backend; migrations not duplicated.'
} finally {
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id }
    $env:DB_PASSWORD = $oldPassword
    $env:DB_URL = $oldUrl
}
