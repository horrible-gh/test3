# Read-only API test. No credentials are stored in this file.
param(
    [string]$Token,
    [ValidateSet('US','EU')]
    [string]$Region = 'US'
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Token)) {
    $secureToken = Read-Host 'Personal access token' -AsSecureString
    $Token = [System.Net.NetworkCredential]::new('', $secureToken).Password
}

$base = if ($Region -eq 'EU') {
    'https://app-eu.getcensus.com/api/v2'
} else {
    'https://app.getcensus.com/api/v2'
}
$headers = @{
    Authorization = "Bearer $($Token.Trim())"
    Accept = 'application/json'
}

function Get-Items {
    param([string]$Path)
    $page = 1
    do {
        $response = Invoke-RestMethod -Method Get `
            -Uri "$base/${Path}?page=$page&per_page=100" -Headers $headers
        if ($response.status -ne 'success') {
            throw "Request failed: $Path"
        }
        $response.data
        $page = $response.pagination.next_page
    } while ($page)
}

$activations = @{}
Get-Items -Path 'activations' | ForEach-Object {
    $activations[$_.id] = $_
}

Get-Items -Path 'syncs' | Select-Object `
    @{Name='Activation';Expression={
        $a = $activations[$_.activation_id]
        if ($a) { $a.name } else { $_.activation_id }
    }},
    @{Name='Group';Expression={
        $a = $activations[$_.activation_id]
        if ($a) { $a.group_id }
    }},
    @{Name='Sync ID';Expression={$_.id}},
    label, status, paused, activation_id |
    Sort-Object Activation, label |
    Format-Table -AutoSize -Wrap
