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
    if ($code -or $run.errors.Count -or $stats.expected -lt 18 -or $stats.unexpected -ne 0 -or
        $stats.skipped -ne 0 -or $stats.flaky -ne 0) {
        throw "Incomplete or failed Playwright suite. Review $report"
    }
    "PASS Playwright $($stats.expected) expected, 0 unexpected, 0 skipped, 0 flaky"

    # Native trace CLI: the deliberate drill must surface its 500 without opening the Trace Viewer.
    $dir = './UI/Playwright/artifacts/diagnosis'
    $started = [datetime]::UtcNow
    $env:LAB_DIAGNOSE = '1'
    try { node $cli test --config ./UI/Playwright/playwright.config.mjs --grep 'order-7 renders' *> $null; $code = $LASTEXITCODE }
    finally { Remove-Item Env:LAB_DIAGNOSE }
    $drill = Get-Content "$dir/report.json" -Raw | ConvertFrom-Json -Depth 100
    $trace = Get-ChildItem "$dir/results" -Recurse -Filter trace.zip | Where-Object LastWriteTimeUtc -ge $started | Select-Object -First 1
    if ($code -ne 1 -or $drill.stats.unexpected -ne 1 -or !$trace) { throw "Diagnosis drill did not fail once with a trace (exit $code)" }
    $cliPath = (Resolve-Path $cli).Path
    # trace open extracts into ./.playwright-cli of the current folder; keep it inside the lab.
    Push-Location ./UI/Playwright
    try {
        $null = node $cliPath trace open $trace.FullName
        if ($LASTEXITCODE) { throw "trace open failed (exit $LASTEXITCODE)" }
        $summary = node $cliPath trace summary --json | ConvertFrom-Json
        $failed = @(node $cliPath trace requests --failed --json | ConvertFrom-Json)
        if ($summary.actions.failed -lt 1 -or $summary.network.errors -ne 1 -or $failed.Count -ne 1 -or
            $failed[0].method -ne 'GET' -or $failed[0].status -ne 500 -or
            ([uri]$failed[0].url).AbsolutePath -ne '/api/orders/order-7') {
            throw 'trace CLI did not report the single 500 from /api/orders/order-7'
        }
    } finally {
        $null = node $cliPath trace close
        Remove-Item ./.playwright-cli -Recurse -Force -ErrorAction SilentlyContinue
        Pop-Location
    }
    "PASS trace CLI summary and requests --failed report GET /api/orders/order-7 500"
} else { 'SKIP UI/Playwright absent from checkout' }
