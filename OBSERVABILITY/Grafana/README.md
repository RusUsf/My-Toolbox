# Grafana — did this request fail?

For the preconfigured viewer sandbox and command-line replay, use [Grafana CLI troubleshooting](CLI.md). The manual authoring exercise below uses a separate instance on the same port. Run one at a time.

A dashboard shows a 500 during a customer search. A second panel shows only 200s. Can both be correct? Prove which trace failed, explain the difference and name one thing the panels cannot tell you.

**Scope** One synthetic second starting 2026-01-01 12:00:00 UTC. Each row represents one service event. `startMs` is its offset from that instant. A request can produce several events. The [original JSON lines](../Request-Logs/events.jsonl) are the independent reference.

## 0. Choose your environment

Run from the repository root in PowerShell 7. The offline path needs only this checkout.

```powershell
pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path ./OBSERVABILITY/Grafana
$lab = './OBSERVABILITY/Grafana'
Get-Command "$lab/Test-Panel.ps1" -Syntax
```

For the UI use a personal disposable Grafana instance. Skip setup if you already have one. The pinned image is pulled on first use and reused from the local cache thereafter. Check the context and that port 3300 is free first.

```powershell
docker context show
docker image ls grafana/grafana
docker run --rm --publish 127.0.0.1:3300:3000 grafana/grafana:13.4.0
```

Open http://127.0.0.1:3300 in a browser and complete the local first sign-in. Use a second shell for the exercises. Ctrl+C in the first shell removes the disposable container and its dashboards. See [Grafana Docker setup](https://grafana.com/docs/grafana/latest/setup-grafana/installation/docker/) if you need an image. Keep this exercise out of shared environments.

## 1. Predict the result before opening a dashboard

```powershell
$lab = './OBSERVABILITY/Grafana'
$events = Import-Csv "$lab/events.csv"
$events | Where-Object status -eq '500'
$events | Where-Object traceId -like 'demo-42*'
./OBSERVABILITY/Request-Logs/Find-Request.ps1 -TraceId demo-42
& "$lab/Test-Panel.ps1" -CsvPath "$lab/events.csv" | ConvertTo-Json
```

Why does the wildcard return more events than the last trace lookup? Count distinct IDs before calling anything a request failure rate.

## 2. Build the two views

1. In your sandbox use **Connections → Add new connection → TestData → Add new data source**. Name it `Lab` and choose **Save & test**. Adding the source requires an organization admin. Reuse an existing TestData source if available.
2. Under **Dashboards** create a dashboard and add a **Table** visualization using Lab. In query A select **CSV Content**. Paste the complete [events.csv](events.csv) including the header. Run the query. Expect five columns and three rows. Call this panel **All service events**.
3. Duplicate the panel. Name the copy **Selected request**. Keep query A unchanged. Under **Transformations** add **Filter data by values**, include rows where `traceId` is equal to `demo-42`. Sort by `startMs` ascending. Predict the rows before applying.
4. Open each panel menu and choose **Inspect → Query**. Refresh and compare the data source and query input. Under **Data** compare the result after transformations. If your version offers an apply-transformations switch, toggle it. Otherwise temporarily disable the filter in the panel editor. Which layer removes the 500?
5. Restore the filter. In **Inspect → Data**, select the transformed result with ordinary CSV, original field names and no display formatting or Excel adjustments. Download the CSV outside the checkout.

The source supplies a fixed CSV. The dashboard clock does not define this fixture's rows. This exercise demonstrates panel filtering. Time-window parity needs a time-aware source.

## 3. Check the export independently

```powershell
$export = Read-Host 'Absolute path to the synthetic panel CSV'
& "$lab/Test-Panel.ps1" -CsvPath $export -TraceId demo-42 | ConvertTo-Json
```

For an offline substitute, use the same shell as step 1.

```powershell
$temp = New-TemporaryFile
try {
    $events | Where-Object traceId -ceq 'demo-42' | Export-Csv $temp
    & "$lab/Test-Panel.ps1" -CsvPath $temp -TraceId demo-42 | ConvertTo-Json
} finally { Remove-Item -LiteralPath $temp.FullName }
```

The checker scopes only the reference and compares every exported row, ignoring order. It accepts only this lab's five columns. Run it with `pwsh -NoProfile -File` for a nonzero process exit on mismatch. Check the sequence separately by sorting numeric offsets.

| Experiment | Expected observation |
| --- | --- |
| All events, omit `-TraceId` | 3 rows, 1 error, 2 distinct requests |
| Exact `demo-42` | 2 rows, 0 errors, gateway then API |
| Change the filter and checker to `demo-420` | 1 API row, status 500 |
| Disable the filter but check `demo-42` | Checker fails with 3 rows instead of 2 |
| Filter to `demo-999` | Empty table after a successful query. Remove the filter to recover all three rows |

## 4. Explain it to a teammate

> Both panels used the same three events. The exact filter excluded the 500 belonging to demo-420. For demo-42 the API ran from +10 to +120 ms inside a 125 ms gateway interval. The two rows leave 15 ms outside the API interval. Identifying what consumed that time needs further evidence.

A 200 alone cannot prove the requested field was present. Follow the [field recipe](../../RECIPES/add-response-field.md) for that question.

## 5. Transfer to a real dashboard with viewer access

Choose one approved panel. Stay read-only. Stop at denied access. Record only a sanitized summary in the authorized workspace.

| Question | Where to look | Independent check |
| --- | --- | --- |
| What is counted? | Panel title, units, query and legend | Distinguish events, distinct requests, rates and percentiles |
| Which data is included? | Source, variables, absolute UTC range, panel overrides | Match identity, environment, time field and boundaries |
| What went to the source? | Inspect → Query and Stats | Check resolved variables, interval, limits, sampling and row count |
| Why does the display differ? | Inspect → Data, transformations and field settings | Compare raw IDs, grouping, reductions, units and null handling |
| Can I reproduce it? | Explore if permitted, or approved native query interface | Replay the same bounded read, match pagination and compare counts and sample IDs |

A timeout leaves the outcome unknown. HTTP 401 or 403 ends the exercise. For a successful empty response check the source, time and filters. For a mismatch check truncation and transformations before reporting an incident. If the underlying query is unavailable, record that gap. Keep inspector payloads private.

**Exit exercise** Have a teammate change one filter in the sandbox. Find the change without opening the panel editor first. Explain the discrepancy, reproduce the intended result and state one unanswered question.

**Verification** Run `pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite Core` for offline fixtures. The [viewer sandbox](CLI.md#3-read-replay-and-verify) checks the provisioned dashboard, CLI replay and real browser exports separately. See the [local results](verification.md).

[Configure TestData](https://grafana.com/docs/grafana/latest/datasources/testdata/configure/) · [Panel inspector](https://grafana.com/docs/grafana/latest/visualizations/panels-visualizations/panel-inspector/) · [Transform data](https://grafana.com/docs/grafana/latest/visualizations/panels-visualizations/query-transform-data/transform-data/)
