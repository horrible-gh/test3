# Read-only API test. No credentials are stored in this file.
param(
    [string]$Key
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Key)) {
    $secureKey = Read-Host 'Base64-encoded API key' -AsSecureString
    $Key = [System.Net.NetworkCredential]::new('', $secureKey).Password
}
$Key = $Key.Trim()

$base = 'https://api.fivetran.com/v1'

function Get-Items {
    param(
        [string]$Path,
        [string]$Accept
    )

    $headers = @{
        Authorization = "Basic $Key"
        Accept = $Accept
    }

    $cursor = $null
    do {
        $uri = "$base/${Path}?limit=1000"
        if ($cursor) {
            $uri += '&cursor=' + [uri]::EscapeDataString($cursor)
        }

        $response = Invoke-RestMethod -Method Get -Uri $uri -Headers $headers
        $response.data.items
        $cursor = $response.data.next_cursor
    } while ($cursor)
}

$groups = @{}
Get-Items -Path 'groups' -Accept 'application/json' | ForEach-Object {
    $groups[$_.id] = $_.name
}

Get-Items -Path 'connections' -Accept 'application/json;version=2' |
    Select-Object @{Name='Destination'; Expression={
        if ($groups.ContainsKey($_.group_id)) {
            $groups[$_.group_id]
        } else {
            $_.group_id
        }
    }}, id, service, schema |
    Sort-Object Destination, schema, id |
    Format-Table -AutoSize -Wrap
