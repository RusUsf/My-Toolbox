# Diagnose an order page with Playwright

This disposable lab runs entirely on 127.0.0.1. The [page](index.html) and [API](server.mjs) share a Node process. No .NET, Postman, account or external web assets are required. In an external repository, use its own UI, approved test host and test runner.

## Read-only discovery in Dev or QA

Use [discover.mjs](discover.mjs) when the question is “which Gateway or App API reads does this page make?” It launches an ephemeral system Edge or Chrome profile. It never accepts credentials in the terminal and never reads or writes cookies, passwords, or Playwright `storageState`. Complete SSO/MFA only in the visible browser. The network guard always aborts `PUT`, `PATCH`, and `DELETE`; `POST` is blocked unless explicitly enabled for SSO and confirmed read-only queries.

```powershell
node ./UI/Playwright/discover.mjs --url 'https://approved-qa.example.invalid/orders/order-7' --headed --browser msedge --allow-read-only-post --output ./UI/Playwright/artifacts/discovery.json
```

Explore only approved read-only pages, then press Enter in the terminal. The artifact contains the UI path, API host and path (query strings removed), method, status, trace ID, and flattened JSON key/type schema. It contains no request/response headers or body values. Keep raw browser traces and HAR files in their authorized environment; they can contain sensitive data.

SSO/MFA and some GraphQL/search APIs use `POST`. The headed example includes `--allow-read-only-post`; use it only after confirming the explored application operations are read-only because it permits every POST during that run. There is deliberately no opt-in for `PUT`, `PATCH`, or `DELETE`. For an unattended synthetic check, use `--wait-ms 1000` instead of interactive login.

For a Production HAR, do not replay it or load it in the browser lab. Inspect it offline from the repository root:

```powershell
./OBSERVABILITY/Read-HarTrace.ps1 -Path (Read-Host 'Absolute path to reviewed HAR') |
    ConvertTo-Json -Depth 20
```

The reader makes no network calls and emits schema types rather than payload values. Review even sanitized output before sharing because route names and field names can still be proprietary.

## Step 0 — Recon

Run from the playbook root in `pwsh -NoProfile`.

```powershell
./FUNDAMENTALS/Get-Preflight.ps1 -Path ./UI/Playwright -Port 43217 -Require node,npm
```

Check for Node 20+, an installed browser and a free port. A missing node_modules directory is expected on a new checkout. Only during approved setup, restore the pinned local packages with `npm --prefix ./UI/Playwright ci --ignore-scripts`. The test runner never installs dependencies.

## 1. Discover

```powershell
$pw = './UI/Playwright/node_modules/@playwright/test/cli.js'
$config = './UI/Playwright/playwright.config.mjs'
node $pw --version
node $pw test --config $config --list
```

[Configuration](playwright.config.mjs) looks for Edge then Chrome in standard installation locations. Override with `$env:LAB_BROWSER = 'chrome'` or `'msedge'`. Clear with `Remove-Item Env:LAB_BROWSER -ErrorAction SilentlyContinue`. Presence does not guarantee that enterprise policy permits launching a browser. An optional fallback, only where approved, is `node $pw install chromium` followed by `$env:LAB_BROWSER = 'chromium'`. This is a separate browser download.

## 2. Understand

The [field recipe](../../RECIPES/add-response-field.md) requires the page to show a friendly name when supplied and the order ID when displayName is null. A failed API call must show an alert. Check the JSON request separately from the HTML document.

| Page | API | Expected observation |
| --- | --- | --- |
| /orders/order-7 | 200 | Heading Sample order, status ready |
| /orders/order-8 | 200, displayName null | Heading order-8, status ready |
| /orders/order-7?fault=401 | 401 | Authentication error alert |
| /orders/order-7?fault=500 | 500 | Server error alert |
| /orders/order-7?fault=malformed | 200, invalid JSON | Invalid order JSON alert |

## 3. Interact

For manual inspection run `node ./UI/Playwright/server.mjs`. Open [the page](http://127.0.0.1:43217/orders/order-7) and compare the Network panel with this command in a second terminal.

```powershell
Invoke-RestMethod http://127.0.0.1:43217/api/orders/order-7 -NoProxy
(Invoke-WebRequest 'http://127.0.0.1:43217/api/orders/order-7?fault=500' -NoProxy -SkipHttpErrorCheck).StatusCode
```

Stop the manual server with Ctrl+C before testing. Playwright owns the test server and refuses to reuse a busy port.

## 4. Practice

```powershell
node $pw test --config $config
```

The [tests](tests/orders.spec.mjs) register waitForResponse before navigation to catch a fast response. The [contract checks](tests/contract.spec.mjs) fetch `/api/openapi.json`, validate live wire responses, and wrap `page.route` fulfillment with the shared zero-dependency validator. A stale mock with a numeric `displayName` or missing `status` fails before it can create a false-positive UI result. The HTML document itself can load successfully while the API fails.

| UI or DevTools | CLI or test equivalent | Evidence |
| --- | --- | --- |
| Inspect heading in Accessibility | getByRole('heading', { name, exact: true }) | Visible computed name |
| Network → Fetch/XHR | waitForResponse, status() and json() | Actual route, code and payload |
| Watch a single flow | `node $pw test --config $config --headed --grep 'order-8'` | Fallback in the installed browser |
| Test runner | `node $pw test --config $config --ui` | Pick a test and inspect steps |
| Trace Viewer → Network and Actions | `node $pw show-trace $trace.FullName` | Correlate the failing assertion and API response |

## 5. Verify a deliberate failure

The normal 500 test expects an alert and passes. This drill keeps the order-7 success expectation and substitutes a 500. Run it separately from -All.

```powershell
$env:LAB_DIAGNOSE = '1'
try {
    node $pw test --config $config --grep 'order-7'
    $code = $LASTEXITCODE
} finally { Remove-Item Env:LAB_DIAGNOSE }
$dir = './UI/Playwright/artifacts/diagnosis'
$run = Get-Content "$dir/report.json" -Raw | ConvertFrom-Json -Depth 100
$run.stats
$trace = Get-ChildItem "$dir/results" -Recurse -Filter trace.zip | Select-Object -First 1
if ($code -ne 1 -or $run.stats.unexpected -ne 1 -or !$trace) { throw 'Unexpected drill result' }
node $pw show-trace $trace.FullName
```

Find GET /api/orders/order-7?fault=500 in Network. Compare expected 200 with actual 500, then inspect the DOM snapshot. If there is no response, check the listener and URL. Separate 401 from 403 and a valid null field from malformed JSON. Rerun the normal command to confirm recovery. Traces use retain-on-failure. Keep raw artifacts local because traces may include headers, DOM and response bodies.

## 6. Automate

```powershell
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
(Get-Content ./UI/Playwright/artifacts/normal/report.json -Raw | ConvertFrom-Json -Depth 100).stats
```

The configured native JSON reporter writes alongside the list reporter. The combined runner checks process exit, report freshness, run errors and counters. Expect at least 13 expected, zero unexpected, zero skipped and zero flaky. This includes live OpenAPI wire checks, schema-checked mocks, and synthetic discovery tests proving read-only POST opt-in, blocked mutations and zero credential/PII canary leakage. A focused run replaces the normal report. The diagnosis directory is separate.

## 7. Transfer

Use the [repository clone workflow](../../README.md#take-the-playbook-to-work). Restore this lab's packages explicitly, then run preflight and -All. For a work project, carry over the evidence checks and use the target project's approved setup. Do not copy its data into the lab.
