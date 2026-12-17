#requires -Version 7.0
$ErrorActionPreference = 'Stop'

if (Test-Path ./APIs/OpenAPI/test.mjs) {
    $artifact = './APIs/OpenAPI/output/openapi-test-summary.json'
    $started = [datetime]::UtcNow
    node ./APIs/OpenAPI/test.mjs
    $code = $LASTEXITCODE
    if (!(Test-Path $artifact) -or (Get-Item $artifact).LastWriteTimeUtc -lt $started) {
        throw "No fresh OpenAPI JSON summary (exit $code)."
    }
    $run = Get-Content $artifact -Raw | ConvertFrom-Json -Depth 100
    if ($code -or $run.counts.total -lt 14 -or $run.counts.passed -ne $run.counts.total -or $run.counts.failed -ne 0) {
        throw "Incomplete or failed OpenAPI suite. Review $artifact"
    }
    "PASS OpenAPI $($run.counts.passed)/$($run.counts.total), 0 failed"
} else { 'SKIP APIs/OpenAPI absent from checkout' }
