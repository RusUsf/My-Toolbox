#requires -Version 7.0
$ErrorActionPreference = 'Stop'

if (Test-Path ./APIs/Gateway/test.mjs) {
    $gatewayArtifact = './APIs/Gateway/output/gateway-test-summary.json'
    $gatewayStarted = [datetime]::UtcNow
    node ./APIs/Gateway/test.mjs
    $gatewayCode = $LASTEXITCODE
    if (!(Test-Path $gatewayArtifact) -or (Get-Item $gatewayArtifact).LastWriteTimeUtc -lt $gatewayStarted) {
        throw "No fresh Gateway JSON summary (exit $gatewayCode)."
    }
    $gatewayRun = Get-Content $gatewayArtifact -Raw | ConvertFrom-Json -Depth 100
    if ($gatewayCode -or $gatewayRun.counts.total -lt 13 -or $gatewayRun.counts.passed -ne $gatewayRun.counts.total -or
        $gatewayRun.counts.failed -ne 0) {
        throw "Incomplete or failed Gateway suite. Review $gatewayArtifact"
    }
    "PASS Gateway $($gatewayRun.counts.passed)/$($gatewayRun.counts.total), 0 failed"
} else { 'SKIP APIs/Gateway absent from checkout' }
