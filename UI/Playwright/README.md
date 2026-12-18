# Diagnose an order page with Playwright

This disposable lab runs entirely on 127.0.0.1. The [detail page](index.html), the interactive [orders list](orders.html) and the [synthetic BFF](server.mjs) share a Node process. No .NET, Postman, account or external web assets are required. In an external repository, use its own UI, approved test host and test runner.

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

The `/orders` page adds the interactions a Data API change usually touches. Every response below is documented in `/api/openapi.json` and carries a W3C `traceparent` header.

| Action on /orders | API | Expected observation |
| --- | --- | --- |
| Load page 1 | `GET /api/orders` → 200 `{ items, nextCursor }` | order-7 and order-8, Next page enabled |
| Click Next page | `GET /api/orders?cursor=…` → 200, `nextCursor: null` | order-9 and order-10, Next page disabled |
| Status `pending`, Search `DRAFT`, Apply filters | `GET /api/orders?q=DRAFT&status=pending` → 200 | One row, order-9 |
| Search with no match | 200, `items: []` | Status reads No matching orders, no alert |
| Save a blank or 41-character name | `PATCH /api/orders/order-9` → 400 `application/problem+json` | Alert shows ProblemDetails `detail`, row unchanged |
| Save a valid name | `PATCH` → 200 BrowserOrder | Row and status show the new name |

Cursors are opaque and bound to their filters; replaying one under other filters returns a 400 problem. Only order-9 is mutable. A `PATCH` to order-7 or order-8 returns 409, so the detail-page fixtures stay stable. The tests reset order-9 through the same `PATCH` before and after each test.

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

The [interaction tests](tests/interactions.spec.mjs) click through `/orders` with `getByRole` and `getByLabel` only. Each click is paired with its response in `Promise.all([page.waitForResponse(...), locator.click()])`. Every captured response, including the 400 problem, is validated with `validateExchange`. A `pageerror` and console listener fails any test that raises an undeclared runtime error. The rename test declares its two expected Chromium `status of 400` console lines.

| UI or DevTools | CLI or test equivalent | Evidence |
| --- | --- | --- |
| Inspect heading in Accessibility | getByRole('heading', { name, exact: true }) | Visible computed name |
| Accessibility tree of the whole view | `toMatchAriaSnapshot()` on `getByRole('main')` | Nav, form, table rows and controls in order |
| Network → Fetch/XHR | waitForResponse, status() and json() | Actual route, code and payload |
| Network → Payload and Headers | `response.request().postDataJSON()`, `response.headers().traceparent` | Sent body, problem `traceId` equals the traceparent trace ID |
| Network → Timing | `response.request().timing()` after `response.finished()` | `responseEnd >= 0` without a CDP session |
| Console and uncaught errors | `page.on('pageerror')`, `page.on('console')` | Zero undeclared runtime errors |
| Watch a single flow | `node $pw test --config $config --headed --grep 'order-8'` | Fallback in the installed browser |
| Test runner | `node $pw test --config $config --ui` | Pick a test and inspect steps |
| Trace Viewer → Network and Actions | `node $pw show-trace $trace.FullName` | Correlate the failing assertion and API response |
| The same trace, headless | `node $pw trace summary --json`, `trace requests --failed --json` | Scriptable counts and the failing request |
| Live DevTools session | `node $pw cli open --browser msedge`, `cli requests`, `cli console` | Ad hoc inspection without writing a test |

### Headless Trace & Live Edge CLI (`playwright trace` & `playwright cli`)

Both subcommands ship with the pinned `@playwright/test`; check `node $pw trace --help` and `node $pw cli --help` first. Each writes a `.playwright-cli/` folder in the current directory. That folder is ignored by Git and search, and `close` empties it. Always close in `finally`.

Query a failing trace without a GUI, for example the drill in section 5:

```powershell
node $pw trace open $trace.FullName
try {
    node $pw trace summary --json | ConvertFrom-Json
    node $pw trace requests --grep '/api/' --failed --json | ConvertFrom-Json
    node $pw trace errors
    node $pw trace console --errors-only
    node $pw trace actions --errors-only
} finally { node $pw trace close }
```

Drive a headless Edge session against the running manual server from section 3. Add `--headed` to watch it. Targets are snapshot refs such as `e15` or a unique locator.

```powershell
node $pw cli open --browser msedge http://127.0.0.1:43217/orders
try {
    node $pw cli snapshot
    node $pw cli fill "getByLabel('Display name')" '   '
    node $pw cli click "getByRole('button', { name: 'Save name' })"
    node $pw cli requests --json            # numbered: GET /api/orders 200, PATCH .../order-9 400
    node $pw cli response-headers 3         # traceparent, application/problem+json
    node $pw cli console                    # Failed to load resource ... 400
    node $pw cli route '**/api/orders*' --status 503 --content-type application/problem+json --body '{"detail":"Simulated outage"}'
    node $pw cli click "getByRole('button', { name: 'Apply filters' })"
    node $pw cli route-list                 # hits=1
} finally { node $pw cli close }
```

**Data hygiene** `playwright trace` and `playwright cli` print raw headers, cookies, request bodies and response bodies. Use them only against the lab or inside the authorized environment, and never paste their output into tickets or chat. When you need evidence to share, use [discover.mjs](discover.mjs) for mutation-blocked, schema-only capture or [Read-HarTrace.ps1](../../OBSERVABILITY/Read-HarTrace.ps1) for an offline PII-redacted HAR summary.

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

The configured native JSON reporter writes alongside the list reporter. The combined runner checks process exit, report freshness, run errors and counters. Expect at least 18 expected, zero unexpected, zero skipped and zero flaky. This includes live OpenAPI wire checks, schema-checked mocks, interactive filter, pagination and rename flows, and synthetic discovery tests proving read-only POST opt-in, blocked mutations and zero credential/PII canary leakage. A focused run replaces the normal report. The diagnosis directory is separate. The runner then repeats the section 5 drill and requires `trace summary --json` and `trace requests --failed --json` to report exactly one GET /api/orders/order-7 500.

## 7. Transfer

Use the [repository clone workflow](../../README.md#take-the-playbook-to-work). Restore this lab's packages explicitly, then run preflight and -All. For a work project, carry over the evidence checks and use the target project's approved setup. Do not copy its data into the lab.
