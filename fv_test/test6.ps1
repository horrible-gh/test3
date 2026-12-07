# Read-only API test.
param([string]$Token)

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

function Get-Items {
    param([string]$Path)
    $page = 1
    do {
        $r = Invoke-RestMethod -Uri "$base/${Path}?page=$page&per_page=100" -Headers $headers
        if ($r.status -ne 'success') { throw "Request failed: $Path" }
        $r.data
        $page = $r.pagination.next_page
    } while ($page)
}

$sources = @{}
$r = Invoke-RestMethod -Uri "$base/sources" -Headers $headers
foreach ($source in $r.data) {
    if ($source.group_id) { $sources[$source.group_id] = $source }
}

$activations = @{}
Get-Items -Path 'activations' | ForEach-Object {
    $activations[$_.id] = $_
}

Get-Items -Path 'syncs' | ForEach-Object {
    $a = $activations[$_.activation_id]
    $g = if ($a) { $a.group_id }
    $source = if ($g) { $sources[$g] }
    [pscustomobject]@{
        Source = if ($source) { $source.name } else { 'Unknown' }
        SourceType = if ($source) { $source.type }
        Activation = if ($a) { $a.name } else { $_.activation_id }
        SyncId = $_.id
        Label = $_.label
        GroupId = $g
        Paused = $_.paused
    }
} | Sort-Object Source, Activation, Label | Format-Table -AutoSize -Wrap
