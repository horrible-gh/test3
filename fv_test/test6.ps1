# Read-only API test.
param(
    [string]$Token,
    [ValidateSet('US','EU')]
    [string]$Region = 'US',
    # Optional override, e.g. http://localhost:8765/api/v2 for the local mock.
    [string]$BaseUrl
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Token)) {
    $secureToken = Read-Host 'Personal access token' -AsSecureString
    $Token = [System.Net.NetworkCredential]::new('', $secureToken).Password
}

$base = if ($BaseUrl) {
    $BaseUrl.TrimEnd('/')
} elseif ($Region -eq 'EU') {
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
        $r = Invoke-RestMethod -Method Get -Uri "$base/${Path}?page=$page&per_page=100" -Headers $headers
        if ($r.status -ne 'success') { throw "Request failed: $Path" }
        $r.data
        $page = $r.pagination.next_page
    } while ($page)
}

# Each activation already carries its own source (id, name, type),
# so no separate /sources lookup by group_id is needed.
$activations = @{}
Get-Items -Path 'activations' | ForEach-Object {
    $activations[$_.id] = $_
}

Get-Items -Path 'syncs' | ForEach-Object {
    $a = if ($_.activation_id) { $activations[$_.activation_id] }
    $source = if ($a) { $a.source }
    [pscustomobject]@{
        Source = if ($source -and $source.name) { $source.name } else { 'Unknown' }
        SourceType = if ($source) { $source.type }
        Activation = if ($a) { $a.name } else { $_.activation_id }
        SyncId = $_.id
        Label = $_.label
        Status = $_.status
        GroupId = if ($a) { $a.group_id }
        Paused = $_.paused
    }
} | Sort-Object Source, Activation, Label | Format-Table -AutoSize -Wrap
