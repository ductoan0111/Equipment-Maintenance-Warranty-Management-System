# Dot-source only in isolated integration suites after the backend is ready.
function New-TestAdminToken([string]$baseUrl, [string]$database, [string]$projectDir) {
    if ($database -notmatch '^session(11|12|13|14|17)_[0-9a-f]{32}$') { throw 'Test admin bootstrap requires an isolated session database.' }
    $password = 'Test-' + [guid]::NewGuid().ToString('N')
    $email = 'admin-' + [guid]::NewGuid().ToString('N') + '@example.com'
    $body = @{email=$email;password=$password;fullName='Integration admin'} | ConvertTo-Json
    $user = Invoke-RestMethod "$baseUrl/api/auth/register" -Method Post -ContentType 'application/json' -Body $body
    $id = [guid]::Parse($user.id).ToString()
    & docker compose --project-directory $projectDir exec -T postgres psql -U maintenance -d $database -v ON_ERROR_STOP=1 -c "UPDATE maintenance.users SET role='ADMIN' WHERE id='$id';" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot provision test admin.' }
    return (Invoke-RestMethod "$baseUrl/api/auth/login" -Method Post -ContentType 'application/json' -Body $body).accessToken
}
