$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
$database = 'session21_' + [guid]::NewGuid().ToString('N')
$settings = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $projectDir '.env')) {
    if ($line -match '^(POSTGRES_PASSWORD|POSTGRES_PORT)=(.*)$') { $settings[$Matches[1]]=$Matches[2].Trim() }
}
$port = if ($settings['POSTGRES_PORT']) { $settings['POSTGRES_PORT'] } else { '5432' }
$keys = @('DB_URL','DB_USER','DB_PASSWORD','SESSION21_DB','SPRING_PROFILES_ACTIVE')
$saved = @{}
foreach ($key in $keys) { $saved[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }
$created = $false
try {
    & docker compose --project-directory $projectDir exec -T postgres createdb -U maintenance $database
    if ($LASTEXITCODE -ne 0) { throw 'Cannot create isolated test database.' }
    $created = $true
    $env:DB_URL="jdbc:postgresql://localhost:$port/$database"
    $env:DB_USER='maintenance'
    $env:DB_PASSWORD=$settings['POSTGRES_PASSWORD']
    $env:SESSION21_DB='true'
    $env:SPRING_PROFILES_ACTIVE='dev'
    Push-Location $PSScriptRoot
    try {
        & .\mvnw.cmd test '-Dtest=SlaPolicyTest,TicketPersistenceTest' '-Duser.timezone=UTC'
        if ($LASTEXITCODE -ne 0) { throw 'Session 21 tests failed.' }
    } finally { Pop-Location }
} finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') }
    if ($created) {
        & docker compose --project-directory $projectDir exec -T postgres dropdb -U maintenance --force $database
        if ($LASTEXITCODE -ne 0) { Write-Warning "Could not remove test database $database" }
    }
}
