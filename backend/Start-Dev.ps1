$ErrorActionPreference = 'Stop'
$envPath = Join-Path (Split-Path $PSScriptRoot -Parent) '.env'
if (-not (Test-Path -LiteralPath $envPath)) { throw 'Create .env from .env.example at project root first.' }
$settings = @{}
foreach ($line in Get-Content -LiteralPath $envPath) {
    if ($line -match '^\s*(POSTGRES_PASSWORD|POSTGRES_PORT|JWT_SECRET)=(.*)$') { $settings[$Matches[1]] = $Matches[2].Trim() }
}
if (-not $settings['POSTGRES_PASSWORD']) { throw 'POSTGRES_PASSWORD is missing in .env.' }
$dbPort = if ($settings['POSTGRES_PORT']) { $settings['POSTGRES_PORT'] } else { '5432' }
$savedPassword = $env:DB_PASSWORD
$savedUrl = $env:DB_URL
$savedJwt = $env:JWT_SECRET
try {
    $env:DB_PASSWORD = $settings['POSTGRES_PASSWORD']
    $env:DB_URL = "jdbc:postgresql://localhost:$dbPort/maintenance_dev"
    if ($settings['JWT_SECRET']) { $env:JWT_SECRET = $settings['JWT_SECRET'] }
    Push-Location $PSScriptRoot
    try {
        & .\mvnw.cmd spring-boot:run '-Dspring-boot.run.profiles=dev'
        if ($LASTEXITCODE -ne 0) { throw 'Backend exited with an error.' }
    } finally { Pop-Location }
} finally {
    $env:DB_PASSWORD = $savedPassword
    $env:DB_URL = $savedUrl
    $env:JWT_SECRET = $savedJwt
}
