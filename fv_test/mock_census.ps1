# Local mock of the Activations API V2 (activations, syncs) for test 6.
# Fake data only. Listens on localhost; no admin rights needed. Ctrl+C to stop.
param(
    [int]$Port = 8765,
    [string]$Token = 'test-token',
    [int]$PageSize = 2
)

$ErrorActionPreference = 'Stop'

# Edge cases on purpose:
# - act_a / act_b share group_id grp_1 but have different sources
# - act_c has no source
# - sync 104 has no activation_id, sync 105 points to a missing activation
# - PageSize 2 forces activations onto 2 pages and syncs onto 3 pages
$activations = @(
    [ordered]@{ id = 'act_a'; name = 'Salesforce'; group_id = 'grp_1'
        source = [ordered]@{ id = 1; name = 'Snowflake Prod'; type = 'snowflake' } }
    [ordered]@{ id = 'act_b'; name = 'HubSpot'; group_id = 'grp_1'
        source = [ordered]@{ id = 2; name = 'BigQuery Mkt'; type = 'bigquery' } }
    [ordered]@{ id = 'act_c'; name = 'Braze'; group_id = 'grp_2'; source = $null }
)

$syncs = @(
    [ordered]@{ id = 101; label = 'Accounts'; activation_id = 'act_a'; status = 'ready'; paused = $false }
    [ordered]@{ id = 102; label = 'Contacts'; activation_id = 'act_b'; status = 'up to date'; paused = $true }
    [ordered]@{ id = 103; label = 'Users'; activation_id = 'act_c'; status = 'failing'; paused = $false }
    [ordered]@{ id = 104; label = 'Orphan'; activation_id = $null; status = 'ready'; paused = $false }
    [ordered]@{ id = 105; label = 'Ghost'; activation_id = 'act_zzz'; status = 'ready'; paused = $false }
)

function Send-Json {
    param($Context, [int]$Code, $Body)
    $json = $Body | ConvertTo-Json -Depth 10
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $Context.Response.StatusCode = $Code
    $Context.Response.ContentType = 'application/json'
    $Context.Response.ContentLength64 = $bytes.Length
    $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Context.Response.Close()
}

function Get-Page {
    param($Items, $Query)
    $page = [int]$Query['page']
    if ($page -lt 1) { $page = 1 }
    $total = $Items.Count
    $last = [Math]::Max(1, [int][Math]::Ceiling($total / $PageSize))

    $slice = New-Object System.Collections.Generic.List[object]
    $start = ($page - 1) * $PageSize
    for ($i = $start; $i -lt [Math]::Min($start + $PageSize, $total); $i++) {
        $slice.Add($Items[$i])
    }

    [ordered]@{
        status = 'success'
        pagination = [ordered]@{
            total_records = $total
            per_page = $PageSize
            prev_page = if ($page -gt 1) { $page - 1 } else { $null }
            page = $page
            next_page = if ($page -lt $last) { $page + 1 } else { $null }
            last_page = $last
        }
        data = $slice.ToArray()
    }
}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Output "Mock API: http://localhost:$Port/api/v2  token: $Token  (Ctrl+C to stop)"

try {
    while ($listener.IsListening) {
        $async = $listener.BeginGetContext($null, $null)
        while (-not $async.AsyncWaitHandle.WaitOne(500)) { }
        $ctx = $listener.EndGetContext($async)
        $req = $ctx.Request
        $path = $req.Url.AbsolutePath.TrimEnd('/')
        Write-Output ('{0:HH:mm:ss} {1} {2}' -f (Get-Date), $req.HttpMethod, $req.Url.PathAndQuery)

        try {
            if ($path -eq '/health') {
                Send-Json $ctx 200 ([ordered]@{ status = 'ok' })
            } elseif ($req.Headers['Authorization'] -ne "Bearer $Token") {
                Send-Json $ctx 401 ([ordered]@{ status = 'error'; message = 'Invalid token' })
            } elseif ($req.HttpMethod -ne 'GET') {
                Send-Json $ctx 405 ([ordered]@{ status = 'error'; message = 'Read-only mock' })
            } elseif ($path -eq '/api/v2/activations') {
                Send-Json $ctx 200 (Get-Page $activations $req.QueryString)
            } elseif ($path -eq '/api/v2/syncs') {
                Send-Json $ctx 200 (Get-Page $syncs $req.QueryString)
            } else {
                Send-Json $ctx 404 ([ordered]@{ status = 'not_found'; message = "No route: $path" })
            }
        } catch {
            Write-Output "Handler error: $_"
            try { Send-Json $ctx 500 ([ordered]@{ status = 'error'; message = "$_" }) } catch { }
        }
    }
} finally {
    $listener.Stop()
    $listener.Close()
}
