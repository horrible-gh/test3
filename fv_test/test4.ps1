# API test with explicit confirmation before starting a sync.
param(
    [string]$Token,
    [long]$Id
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Token)) {
    $secureToken = Read-Host 'Personal access token' -AsSecureString
    $Token = [System.Net.NetworkCredential]::new('', $secureToken).Password
}

$base = 'https://app.getcensus.com/api/v2'
$headers = @{
    Authorization = "Bearer $($Token.Trim())"
    Accept = 'application/json'
}

if ($Id -le 0) {
    $Id = [long](Read-Host 'Sync ID')
}
if ($Id -le 0) { throw 'Invalid Sync ID' }

$sync = (Invoke-RestMethod -Method Get -Uri "$base/syncs/$Id" -Headers $headers).data
$sync | Select-Object id, label, activation_id, status, paused | Format-List

if ($sync.paused) {
    Write-Host 'Sync is paused. No changes made. Select an enabled test sync.'
    return
}

if ((Read-Host 'Confirm this is an authorized test sync. Type START to trigger') -cne 'START') {
    Write-Host 'Canceled. No changes made.'
    return
}

$response = Invoke-RestMethod -Method Post `
    -Uri "$base/syncs/$Id/trigger?force_full_sync=false" -Headers $headers
$response | ConvertTo-Json -Depth 5
if ($response.status -ne 'success' -or -not $response.data.sync_run_id) {
    throw 'Sync was not confirmed as triggered'
}
$RunId = $response.data.sync_run_id

Write-Host "Sync Run ID: $RunId"
$deadline = (Get-Date).AddMinutes(5)
do {
    $run = (Invoke-RestMethod -Method Get -Uri "$base/sync_runs/$RunId" -Headers $headers).data
    Write-Host ("{0:HH:mm:ss} Status: {1}" -f (Get-Date), $run.status)

    if ($run.canceled -or $run.status -notin @('queued','working')) {
        $run | Select-Object id, sync_id, status, canceled, completed_at,
            records_processed, records_updated, records_invalid, records_failed,
            error_code, error_message | Format-List
        return
    }

    Start-Sleep -Seconds 5
} while ((Get-Date) -lt $deadline)

Write-Host "Polling timed out. Sync Run ID $RunId may still be running."
