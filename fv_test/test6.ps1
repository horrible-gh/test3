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
    # Compute values first: Windows PowerShell 5.1 cannot parse an if without
    # else as a hashtable value (it looks past the newline for an else).
    $a = $null
    if ($_.activation_id) { $a = $activations[$_.activation_id] }

    $sourceName = 'Unknown'
    $sourceType = $null
    $activationName = $_.activation_id
    $groupId = $null
    if ($a) {
        $activationName = $a.name
        $groupId = $a.group_id
        if ($a.source) {
            if ($a.source.name) { $sourceName = $a.source.name }
            $sourceType = $a.source.type
        }
    }

    [pscustomobject]@{
        Source = $sourceName
        SourceType = $sourceType
        Activation = $activationName
        SyncId = $_.id
        Label = $_.label
        Status = $_.status
        GroupId = $groupId
        Paused = $_.paused
    }
} | Sort-Object Source, Activation, Label | Format-Table -AutoSize -Wrap
