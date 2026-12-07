# Read-only API test.
param(
    [string]$Key,
    [string]$Token
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Key)) {
    $secureKey = Read-Host 'Base64-encoded API key for the target account' -AsSecureString
    $Key = [System.Net.NetworkCredential]::new('', $secureKey).Password
}
if ([string]::IsNullOrWhiteSpace($Token)) {
    $secureToken = Read-Host 'Personal access token' -AsSecureString
    $Token = [System.Net.NetworkCredential]::new('', $secureToken).Password
}

$fv = 'https://api.fivetran.com/v1'
$av = 'https://app.getcensus.com/api/v2'
$basic = @{
    Authorization = "Basic $($Key.Trim())"
    Accept = 'application/json'
}
$bearer = @{
    Authorization = "Bearer $($Token.Trim())"
    Accept = 'application/json'
}

$account = (Invoke-RestMethod -Uri "$fv/account/info" -Headers $basic).data
$groups = @{}
$cursor = $null
do {
    $uri = "$fv/groups?limit=1000"
    if ($cursor) {
        $uri += '&cursor=' + [uri]::EscapeDataString($cursor)
    }
    $r = Invoke-RestMethod -Uri $uri -Headers $basic
    foreach ($g in $r.data.items) {
        $groups[$g.id] = $g.name
    }
    $cursor = $r.data.next_cursor
} while ($cursor)

function Get-Items {
    param([string]$Path)
    $page = 1
    do {
        $r = Invoke-RestMethod -Uri "$av/${Path}?page=$page&per_page=100" -Headers $bearer
        if ($r.status -ne 'success') { throw "Request failed: $Path" }
        $r.data
        $page = $r.pagination.next_page
    } while ($page)
}

$sources = @{}
$r = Invoke-RestMethod -Uri "$av/sources" -Headers $bearer
foreach ($source in $r.data) {
    $sources[$source.group_id] = $source.name
}

$activations = @{}
Get-Items -Path 'activations' | ForEach-Object {
    $activations[$_.id] = $_
}

Write-Host "Account: $($account.account_name)"
Write-Host "Account ID: $($account.account_id)"
Write-Host "Account groups: $($groups.Count)"

$rows = @(Get-Items -Path 'syncs' | ForEach-Object {
    $a = $activations[$_.activation_id]
    $g = if ($a) { $a.group_id }
    $matched = $g -and $groups.ContainsKey($g)
    [pscustomobject]@{
        Account = if ($matched) { $account.account_name } else { 'Not matched' }
        Source = if ($g -and $sources.ContainsKey($g)) { $sources[$g] } else { '' }
        Activation = if ($a) { $a.name } else { $_.activation_id }
        SyncId = $_.id
        Label = $_.label
        GroupId = $g
        Paused = $_.paused
    }
})

Write-Host "Matched syncs: $(@($rows | Where-Object { $_.Account -ne 'Not matched' }).Count)"
Write-Host "Unmatched syncs: $(@($rows | Where-Object { $_.Account -eq 'Not matched' }).Count)"
$rows | Sort-Object Account, Source, Activation, Label | Format-Table -AutoSize -Wrap
