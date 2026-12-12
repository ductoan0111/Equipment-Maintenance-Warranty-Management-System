$ErrorActionPreference = 'Stop'
$projectDir = Split-Path $PSScriptRoot -Parent
Push-Location $projectDir
try {
    & docker compose up -d --wait
    if ($LASTEXITCODE -ne 0) { throw 'Docker PostgreSQL is not ready.' }
    Push-Location $PSScriptRoot
    try {
        & .\mvnw.cmd clean package
        if ($LASTEXITCODE -ne 0) { throw 'Unit tests or build failed.' }
    } finally { Pop-Location }
    foreach ($session in @(11, 14)) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "Test-Session$session.ps1")
        if ($LASTEXITCODE -ne 0) { throw "PostgreSQL integration suite $session failed." }
    }
    Write-Output 'SUCCESS: Session 15 unit tests and PostgreSQL CRUD/conflict integration suites passed.'
} finally { Pop-Location }
