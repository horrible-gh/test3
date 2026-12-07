# Read-only API test.
param([string]$Key)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Key)) {
    $secureKey = Read-Host 'Base64-encoded API key' -AsSecureString
    $Key = [System.Net.NetworkCredential]::new('', $secureKey).Password
}
$headers = @{
    Authorization = "Basic $($Key.Trim())"
    Accept = 'application/json'
}

try {
    $response = Invoke-RestMethod -Method Get `
        -Uri 'https://api.fivetran.com/v1/account/info' -Headers $headers
    $response.data | Select-Object account_id, account_name | Format-List
} catch {
    if ($_.Exception.Response) {
        Write-Host "HTTP status: $([int]$_.Exception.Response.StatusCode)"
    }
    Write-Host $_.Exception.Message
    if ($_.ErrorDetails.Message) { Write-Host $_.ErrorDetails.Message }
}
