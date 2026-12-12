# ADO-<WorkItemId> working notes: <Title>

> **Ephemeral local scratchpad.** ADO owns ticket state and decisions. The Git PR owns code. Only the reviewed `summary.md` leaves this folder. Keep the folder outside every Git checkout. Record sanitized routes, object names, counts, timings and `TraceId` values. Never record tokens, cookies, connection strings, personal data or raw payloads.

## Work item context

Seeded once at <CreatedUtc>. Re-read ADO for the current state instead of editing it here.

| Field | Value |
| --- | --- |
| ID | <WorkItemId> |
| Title | <Title> |
| Type | <WorkItemType> |
| State when seeded | <State> |
| Acceptance question | <which observation closes this ticket> |
| Target repos and DBs | <repo and branch, database, environment> |

## Session handoff

Overwrite this section at the end of every session. A fresh session reads it first and needs no chat history.

- **Updated (UTC)** <timestamp>
- **Current state** <what is proven, what is open, which hypothesis is live>
- **Single next verification step** <one command or check and the observation you expect>
- **Blocked on** <access, owner or decision, or none>

## Hypotheses log

Status is `Testing`, `Confirmed` or `Refuted`. A row leaves `Testing` only with the exact artifact or command that proved or disproved it.

| ID | Hypothesis | Status | Evidence: command or artifact path | UTC |
| --- | --- | --- | --- | --- |
| H1 | | Testing | | |

## Diagnostics and stored procedure / query lab

One row per run. Hold role, parameters and time window constant between `before/` and `after/`. Save output to a file and point to it.

| UTC | Command, stored procedure or query with sanitized parameters | Duration ms | Rows | TraceId | Artifact in `before/` or `after/` |
| --- | --- | --- | --- | --- | --- |
| | | | | | |

## Candidate touchpoints

Write each as `repo -> path/to/file.ext:Lstart-Lend`. Promote confirmed rows to `summary.md`.

| Touchpoint | Found via HAR, Playwright, logs, ADO search or `git grep` | Hypothesis | Status |
| --- | --- | --- | --- |
| | | H1 | Candidate |
