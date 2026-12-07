# API test with explicit confirmation before starting a sync.
param(
    [string]$Key,
    [string]$Id
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Key)) {
    $secureKey = Read-Host 'Base64-encoded API key' -AsSecureString
    $Key = [System.Net.NetworkCredential]::new('', $secureKey).Password
}
if ([string]::IsNullOrWhiteSpace($Id)) {
    $Id = Read-Host 'Connection ID'
}

$headers = @{
    Authorization = "Basic $($Key.Trim())"
    Accept = 'application/json;version=2'
}

$Id = $Id.Trim()
$uri = 'https://api.fivetran.com/v1/connections/' + [uri]::EscapeDataString($Id)
$connection = (Invoke-RestMethod -Method Get -Uri $uri -Headers $headers).data

$connection | Select-Object id, group_id, service, schema, paused, schedule_type,
    @{Name='setup_state';Expression={$_.status.setup_state}},
    @{Name='sync_state';Expression={$_.status.sync_state}},
    succeeded_at, failed_at | Format-List

if ($connection.paused -or $connection.status.setup_state -ne 'connected' -or $connection.status.sync_state -eq 'syncing') {
    Write-Host 'Connection is not ready to start. No changes made.'
    return
}

if ((Read-Host 'Confirm this is an authorized test connection. Type START to trigger sync') -cne 'START') {
    Write-Host 'Canceled. No changes made.'
    return
}

$response = Invoke-RestMethod -Method Post -Uri "$uri/sync" -Headers $headers `
    -ContentType 'application/json' -Body '{"force":false}'

$response | ConvertTo-Json -Depth 10
