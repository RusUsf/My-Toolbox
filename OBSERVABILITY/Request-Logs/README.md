# Did the API fail during this request?

A gateway and API record synthetic request **start** times in UTC. A nearby error appears in the same second. Identify which request it belongs to.

From the repository root, inspect the [three events](events.jsonl) in an editor. Then reproduce the investigation in PowerShell 7.

```powershell
$events = Get-Content ./OBSERVABILITY/Request-Logs/events.jsonl | ConvertFrom-Json
$events | Where-Object status -eq 500 | Select-Object traceId, service
$timeline = @(./OBSERVABILITY/Request-Logs/Find-Request.ps1 -TraceId demo-42)
$timeline | Format-Table
ConvertTo-Json -InputObject $timeline
```

| UI operation in a log viewer | CLI or object equivalent | Check |
| --- | --- | --- |
| Select a source and UTC range | Read the fixture covering 12:00:00–12:00:01 UTC on 2026-01-01 | Three rows |
| Filter status to 500 | Filter the status property above | Only demo-420 |
| Clear status, match traceId exactly | Pass demo-42 to the script | Two rows |
| Sort by start ascending | Sort-Object StartUtc | Gateway then API |

Both demo-42 rows report 200. A substring search would also find demo-420 and could lead to a false incident report. The 125 ms gateway interval contains the 110 ms API interval. Adding them double counts time. The remaining 15 ms cannot be attributed to a specific component from these rows. A successful status also says nothing about a missing response field.

For a real Grafana comparison, identify the panel's data source, query, variables, time field, transformations and row limits. Use its supported query API with the same scope. Compare IDs and counts before interpreting results. This exercise uses local files only.

The script accepts a small JSON Lines export via `-Path`. Use ISO timestamps with explicit offsets. It loads matching rows for sorting. No match yields an empty pipeline. Invalid JSON, missing correlation fields or an unreadable file stop execution. Check export completeness before treating an empty result as evidence.

[Local checks](../../tests/Test-Examples.ps1) cover the fixture. Live UI and backend parity remain unverified.
