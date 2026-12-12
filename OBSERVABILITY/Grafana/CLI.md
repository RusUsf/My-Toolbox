# Grafana CLI troubleshooting with gcx

**Did a 500 affect the selected request?** Start from one known panel. Trace its definition to a query, compare the returned data with the display and leave a short reproducible finding.

[Local verification record](verification.md) · [Automated browser check](Test-Viewer.mjs) · [Manual panel exercise](README.md)

Use [gcx](https://github.com/grafana/gcx/tree/v1.10.0) for remote reads. [grafanactl](https://grafana.com/docs/grafana/latest/ai-tools/grafana-cli/grafanactl/) is being deprecated. The server's `grafana cli` handles local administration. Neither server administration nor dashboard editing is needed here.

## 1. Offline rehearsal

From the repo root in PowerShell 7, run these without Docker, credentials or network access.

```powershell
$lab = './OBSERVABILITY/Grafana'
pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path $lab
& "$lab/Test-Grafana.ps1" | ConvertTo-Json
./OBSERVABILITY/Request-Logs/Find-Request.ps1 -TraceId demo-420
```

The [dashboard](lab/requests.json) contains the TestData CSV query and an exact include filter. The [simulated query response](lab/frame.json) stores one column per array in schema order. Find the index of the 500 in the status column. At the same index read the trace ID and duration. Check against the independent JSON lines lookup.

| Stage | Rows | HTTP 500 events |
| --- | ---: | ---: |
| Query A, all service events | 3 | 1 |
| Panel filter, demo-42 | 2 | 0 |
| Independent lookup, demo-420 | 1 | 1 |

The checker converts the frame to rows, applies the one supported filter and validates both sets against the [request log](../Request-Logs/events.jsonl). It ignores row order. It cannot evaluate arbitrary Grafana transformations. A frame with zero rows fails this particular acceptance test because three rows are expected.

## 2. Prepare the optional viewer sandbox

Use an approved [gcx release](https://github.com/grafana/gcx/releases/tag/v1.10.0) and a local Docker engine with `grafana/grafana:13.4.0` already available. Verify the archive against the published SHA-256 before extraction. No PATH changes are necessary. These commands use the [1.10 CLI reference](https://github.com/grafana/gcx/blob/v1.10.0/docs/sources/cli-reference.md). Check the installed version's help first.

```powershell
$lab = './OBSERVABILITY/Grafana'
$gcx = Read-Host 'Absolute path to approved gcx executable'
$env:GCX_TELEMETRY = 'disabled'
& $gcx version
& $gcx api --help
& $gcx dashboards get --help
docker context show
docker compose version
$compose = @('compose','-f',"$lab/compose.yaml")
docker @compose config --quiet
docker @compose ps --all
docker image inspect grafana/grafana:13.4.0 --format '{{.Id}}'
```

Stop if the project already exists, port 3300 is occupied, the context is remote, or a prerequisite is missing. `Test-Grafana.ps1` clears Grafana connection overrides only for each child `gcx` call and restores the shell environment afterward. The disposable instance allows anonymous Viewer reads on loopback. Keep it on a personal machine with synthetic data only. Its dashboard and source are provisioned from read-only files.

```powershell
docker @compose up -d --wait --wait-timeout 90
if ($LASTEXITCODE) { throw 'Grafana startup failed' }
$localArgs = @('--config',"$lab/lab/gcx.yaml",'--context','lab')
& $gcx @localArgs api /api/health -o json
```

Compose waits for the local health endpoint while Grafana initializes its database. Expect database status OK. Check the dashboard at [Request investigation](http://127.0.0.1:3300/d/lab-requests/request-investigation). If provisioning is incomplete, check `docker @compose logs --tail 30 grafana` locally. Stop on denied access.

## 3. Read, replay and verify

Compare the v2 resource with the classic dashboard. Find the source referenced by the first query and confirm its type. The lab's organization ID is 1.

```powershell
$resource = & $gcx @localArgs dashboards get lab-requests -o json
if ($LASTEXITCODE) { throw 'Dashboard resource read failed' }
$spec = ($resource | ConvertFrom-Json).spec
$spec.timeSettings | Select-Object from,to,timezone
$spec.elements.'panel-1'.spec.data.spec.queries[0].spec.query.datasource.name
$source = & $gcx @localArgs datasources get lab-events -o json
if ($LASTEXITCODE) { throw 'Data source read failed' }
($source | ConvertFrom-Json).spec.type
```

```powershell
$raw = & $gcx @localArgs api /api/dashboards/uid/lab-requests -o json
if ($LASTEXITCODE) { throw 'Dashboard read failed' }
$panel = ($raw | ConvertFrom-Json).dashboard.panels[0]
$panel.targets | Select-Object refId, scenarioId
$panel.transformations[0].options.filters | ConvertTo-Json -Depth 6
pwsh -NoProfile -File "$lab/Test-Grafana.ps1" -GcxPath $gcx
if ($LASTEXITCODE) { throw 'Local replay failed' }
```

The local check uses the classic dashboard GET for its known JSON shape. It validates the dashboard and submits a fixed read query through `gcx api /api/ds/query -d @-` with JSON on stdin. The POST evaluates TestData without changing the dashboard. The window is 12:00:00–12:00:01 UTC on 2026-01-01. Static CSV does not test time filtering. Expect `Mode=Local` and the same counts as step 1.

In **Inspect → Data → Data options**, disable **Formatted data** and **Download for Excel**. With **Apply panel transformations** off, expect three rows even though the panel shows two. Enable it to see only demo-42. [Check the actual UI export](README.md#3-check-the-export-independently). Under **Query**, compare A and the source UID.

For automated verification use the existing [Playwright lab](../../UI/Playwright/README.md) dependencies and Edge. This optional check uses a fresh browser context, compares the rendered table, downloads both CSV variants and runs Test-Panel on each. Browser downloads disappear when the browser closes. Core stays offline.

```powershell
node "$lab/Test-Viewer.mjs"
if ($LASTEXITCODE) { throw 'Grafana browser check failed' }
```

Try the wrong scope by passing the unfiltered events.csv to Test-Panel with `-TraceId demo-42`. Expect a nonzero exit. After the exercise remove only your disposable project and its anonymous volume.

```powershell
docker @compose down --volumes
docker @compose ps --all
```

## 4. Transfer one approved investigation to work

Use a separate workplace shell, approved CLI configuration and the team's authentication flow. Never use the lab YAML or Test-Grafana against a work server. [Authentication](https://github.com/grafana/gcx/blob/v1.10.0/docs/sources/authentication.md) and [configuration precedence](https://github.com/grafana/gcx/blob/v1.10.0/docs/sources/configuration.md) vary between Cloud and self-hosted setups. Do not copy browser sessions or put credentials in commands. If only UI access is approved, stay in Inspect and record the visibility gap.

**Before any live request**, confirm the server, organization, identity, environment, dashboard UID, panel ID, time range and permitted source. Check for environment overrides without displaying values. Use a known context with a verified destination. Avoid config dumps and verbose HTTP output.

```powershell
Get-Command gcx
gcx version
gcx config current-context
Get-ChildItem Env: | Where-Object Name -Match '^(GCX_|GRAFANA_)' | Select-Object Name
gcx dashboards get --help
gcx datasources get --help
$ctx = Read-Host 'Confirmed context'
$uid = Read-Host 'Approved dashboard UID from /d/<uid>/...'
$definition = gcx --context $ctx dashboards get $uid -o json
if ($LASTEXITCODE) { throw 'Dashboard read failed. Stop here.' }
$doc = $definition | ConvertFrom-Json
$doc | Select-Object apiVersion,kind
```

Locate the selected panel locally. Classic resources typically use `spec.panels` with nested rows. V2 uses `spec.elements`. Prefer Inspect for library panels, repeated panels and resolved variables. A saved definition alone cannot establish what executed. Capture the resolved source UID for each query, including any mixed sources. If authorized, use `gcx --context $ctx datasources get $sourceUid -o json` in memory to confirm type. Dashboard read, source metadata and actual query permissions are separate.

## 5. Correlate the signals

Choose only the commands supported by that source. The examples below are independent synthetic templates. Replace the sample window, labels, metric, queries and UIDs with approved equivalents from Inspect. Self-hosted installations may require separately configured endpoints. For OpenSearch or SQL use the approved query interface for that backend. LogQL only applies to Loki.

```powershell
gcx metrics query --help
gcx logs query --help
gcx traces query --help
$window = @('--from','2026-01-01T12:00:00Z','--to','2026-01-01T12:05:00Z')
$scope = @('--context',$ctx)
```

**Metrics.** Did the API's 5xx rate rise? Match the panel step and lookback. A rate is measured per second. The first point can use samples before the display window.

```powershell
$metrics = gcx @scope metrics query -d lab-prom 'sum(rate(http_requests_total{service="api",status=~"5.."}[1m]))' @window --step 15s -o json
if ($LASTEXITCODE) { throw 'Metrics query failed' }
```

**Logs.** For JSON logs, parse the field before matching the exact ID. Compare the result with Explore under the same identity. Reaching 50 lines means coverage is uncertain. Split the window and account for overlapping boundaries before counting.

```powershell
$logs = gcx @scope logs query -d lab-loki '{service="api"} | json | __error__="" | traceId="demo-42"' @window --limit 50 -o json
if ($LASTEXITCODE) { throw 'Log query failed' }
```

**Traces.** Search Tempo for slow API spans. Match an actual trace ID from logs or a linked exemplar before attributing a request. The lab's demo-42 is a correlation label, not a Tempo trace ID.

```powershell
$traces = gcx @scope traces query -d lab-tempo '{ resource.service.name = "api" && duration > 100ms }' @window --limit 20 -o json
if ($LASTEXITCODE) { throw 'Trace query failed' }
```

Use `ConvertFrom-Json` on successful results inside the approved environment. Check result shape, warnings, partial responses, sampling and limits before counting. For a known Grafana-managed alert, inspect `gcx alert rules get --help` and read only its approved UID. Compare threshold, evaluation interval and pending duration with the incident. Current rule configuration alone cannot prove historical firing.

| Observation | Action |
| --- | --- |
| CLI missing or unsupported command | Record the version gap and use the approved UI |
| Timeout or no HTTP response | Outcome unknown. Retry a transient bounded read at most once |
| 401 or 403 | Stop. Record the denied operation without the response body |
| Query error inside a successful HTTP response | Check each query reference before interpreting frames |
| Successful empty result | Check UTC interval, role, variables, labels and ingestion delay |
| Different totals | Compare query step, timezone, transform order, grouping, pagination and caps |

## 6. Close the investigation

Use the [task workflow](../../RECIPES/ado-task-workflow.md). Keep private details in the approved workspace. A minimal synthetic handoff follows.

> At 12:00:00 UTC, query A returned three service events. Both demo-42 events were 200. The only 500 belonged to demo-420. The exact panel filter excludes that event. We still need application evidence to establish whether the response contained the requested field.

**Completion check** Reproduce one known panel, detect an intentionally wrong scope, explain a missing result, connect a second signal by ID and state one remaining uncertainty. Record which checks were offline, local or workplace observations. Use `pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite Core` for offline regressions.
