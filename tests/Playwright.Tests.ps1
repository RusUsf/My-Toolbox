#requires -Version 7.0
$ErrorActionPreference = 'Stop'

if (Test-Path ./UI/Playwright/package.json) {
    $cli = './UI/Playwright/node_modules/@playwright/test/cli.js'
    if (!(Test-Path $cli)) { throw 'Missing local Playwright dependency. See UI/Playwright/README.md.' }
    if ($env:LAB_DIAGNOSE -eq '1') { throw 'Clear LAB_DIAGNOSE before running the regression suite.' }
    $report = './UI/Playwright/artifacts/normal/report.json'
    $started = [datetime]::UtcNow
    node $cli test --config ./UI/Playwright/playwright.config.mjs
    $code = $LASTEXITCODE
    if (!(Test-Path $report) -or (Get-Item $report).LastWriteTimeUtc -lt $started) {
        throw "No fresh Playwright JSON report. Check the browser, port and configuration (exit $code)."
    }
    $run = Get-Content $report -Raw | ConvertFrom-Json -Depth 100
    $stats = $run.stats
    if ($code -or $run.errors.Count -or $stats.expected -lt 13 -or $stats.unexpected -ne 0 -or
        $stats.skipped -ne 0 -or $stats.flaky -ne 0) {
        throw "Incomplete or failed Playwright suite. Review $report"
    }
    "PASS Playwright $($stats.expected) expected, 0 unexpected, 0 skipped, 0 flaky"
} else { 'SKIP UI/Playwright absent from checkout' }
