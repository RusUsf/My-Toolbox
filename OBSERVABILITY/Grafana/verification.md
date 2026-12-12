# Grafana viewer lab verification

**Integration tested locally on 2026-12-12 UTC.** Starting at commit `4e0f373`, gcx rejected the lab configuration [E1]. After specifying the organization and waiting for readiness, the CLI and Edge agreed on which events belonged to demo-42 [E2–E4].

## Observed facts

Windows, PowerShell 7.6.10, Compose 2.40.3, Grafana OSS 13.4.0, gcx 1.10.0, Node 25.2.1 and Edge 158.0.4370.45. The local anonymous Viewer used synthetic TestData on loopback. Reproduce with [CLI steps 1–3](CLI.md#1-offline-rehearsal) from the repository root.

| ID | Check | Observed result |
| --- | --- | --- |
| E1 | Initial `gcx api /api/health` | Missing organization or stack ID. After configuring organization 1, an early read during migration returned EOF. The ready server reported database OK. |
| E2 | `docker compose -f ./OBSERVABILITY/Grafana/compose.yaml up -d --pull never --wait --wait-timeout 90` | Clean start reached healthy. |
| E3 | `pwsh -NoProfile -File "$lab/Test-Grafana.ps1" -GcxPath $gcx` | Exit 0. Read dashboard v2, source metadata and classic panel. Replayed A for 12:00:00–12:00:01 UTC on 2026-01-01. |
| E4 | `node ./OBSERVABILITY/Grafana/Test-Viewer.mjs` | Exit 0. Two rendered events. Both inspector CSV variants matched the independent JSON lines fixture. |
| E5 | `pwsh -NoProfile -File "$lab/Test-Panel.ps1" -CsvPath "$lab/events.csv" -TraceId demo-42` | Expected rejection, exit 1. Three source rows cannot pass as two selected rows. |
| E6 | `pwsh -NoProfile -File ./tests/Test-Examples.ps1` and the same command with `-All` | Both exited 0. Core, Playwright, Docker, Gateway, Postman and HospitalLab passed. E3 and E4 are separate opt-in checks. |

```json
{
  "Mode": "Local",
  "SourceRows": 3,
  "Source500": 1,
  "SelectedRows": 2,
  "Selected500": 0,
  "renderedRows": 2,
  "verifiedCsv": ["all", "demo-42"]
}
```

## Changes and limits

- `lab/gcx.yaml:6` and `compose.yaml:6-10` address E1. `Test-Grafana.ps1:28-41,61-62` verifies the source and uses the dashboard range [E2–E3].
- `Test-Viewer.mjs` reuses the optional UI lab dependencies. The [guide](CLI.md#3-read-replay-and-verify) covers both export modes [E4–E5]. Offline consumers need no extra tools [E6].
- The single 500 belongs to demo-420. These static rows cannot establish time filtering, workplace access, real backend behavior or the cause of that failure. A future work investigation needs an approved, time-aware source and the same viewer scope.
