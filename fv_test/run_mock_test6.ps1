# Runs test 6 against the local mock API and checks the result. Fake token only.
param([int]$Port = 8765)

$ErrorActionPreference = 'Stop'
$token = 'test-token'
$base = "http://localhost:$Port/api/v2"
$failed = 0

$job = Start-Job -FilePath (Join-Path $PSScriptRoot 'mock_census.ps1') -ArgumentList $Port, $token
try {
    $ready = $false
    for ($i = 0; $i -lt 40 -and -not $ready; $i++) {
        if ($job.State -ne 'Running') { break }
        try {
            Invoke-RestMethod -Uri "http://localhost:$Port/health" | Out-Null
            $ready = $true
        } catch {
            Start-Sleep -Milliseconds 250
        }
    }
    if (-not $ready) {
        Receive-Job $job -Keep | Out-String | Write-Host
        throw "Mock server did not start (job state: $($job.State))"
    }

    $out = $null
    try {
        $out = & (Join-Path $PSScriptRoot 'test6.ps1') -Token $token -BaseUrl $base |
            Out-String -Width 200
        Write-Host $out
    } catch {
        Write-Host "FAIL  test6.ps1 threw: $_" -ForegroundColor Red
        Write-Host $_.ScriptStackTrace
        $failed++
    }

    $log = Receive-Job $job -Keep | Out-String
    if ($null -ne $out) {
        $checks = [ordered]@{
            'activations read over 2 pages' =
                ([regex]::Matches($log, 'GET /api/v2/activations\?page=\d+&per_page=100')).Count -eq 2
            'syncs read over 3 pages' =
                ([regex]::Matches($log, 'GET /api/v2/syncs\?page=\d+&per_page=100')).Count -eq 3
            'all 5 syncs listed' =
                @(101..105 | Where-Object { $out -match "\b$_\b" }).Count -eq 5
            'source name from activation (Snowflake Prod)' = $out -match 'Snowflake Prod'
            'second source in same group (BigQuery Mkt)' = $out -match 'BigQuery Mkt'
            'missing activation shown by id (act_zzz)' = $out -match 'act_zzz'
            'no handler errors in mock' = $log -notmatch 'Handler error'
        }
        foreach ($name in $checks.Keys) {
            if ($checks[$name]) {
                Write-Host "PASS  $name" -ForegroundColor Green
            } else {
                Write-Host "FAIL  $name" -ForegroundColor Red
                $failed++
            }
        }
    }

    if ($failed) {
        Write-Host '--- mock server log ---'
        Write-Host $log
    } else {
        Write-Host 'ALL PASS' -ForegroundColor Green
    }
} finally {
    Stop-Job $job -ErrorAction SilentlyContinue
    Remove-Job $job -Force -ErrorAction SilentlyContinue
}

if ($failed) { exit 1 }
