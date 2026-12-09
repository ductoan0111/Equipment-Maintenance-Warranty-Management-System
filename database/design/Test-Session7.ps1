$ErrorActionPreference = 'Stop'
$projectDir = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$schemaName = 'session7_check_' + [guid]::NewGuid().ToString('N')
$ddl = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'session7.sql') -Raw -Encoding UTF8
$checks = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'verify-session7.sql') -Raw -Encoding UTF8
# Schema moi chi ton tai trong transaction; loi SQL cung rollback khi psql thoat.
$sql = "BEGIN;`nCREATE SCHEMA $schemaName;`nSET LOCAL search_path TO $schemaName;`n$ddl`n$checks`nROLLBACK;"
$previousEncoding = $OutputEncoding
try {
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $sql | docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1
    if ($LASTEXITCODE -ne 0) { throw 'Session 7 design verification failed.' }
} finally { $OutputEncoding = $previousEncoding }
