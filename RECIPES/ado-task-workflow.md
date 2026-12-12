# Work one ADO task from local evidence to a single summary

**Question** How does local exploration stay fast and resumable across sessions without becoming a second source of truth or leaking into Git?

The funnel runs one way. ADO seeds a local workspace, the workspace collects evidence, `summary.md` distills it and a person posts the reviewed result. Nothing else leaves the workspace.

| Artifact | Owns | Lifetime |
| --- | --- | --- |
| ADO work item | Ticket state, decisions and acceptance | System of record |
| Git PR | Code and configuration | System of record |
| `summary.md` from the [evidence template](../TEMPLATES/change.md) | The one distilled, cited update | Until posted and the ticket closes |
| `notes.md` from the [task notes template](../TEMPLATES/task-notes.md), `before/`, `after/`, `evidence/` | Hypotheses, commands, sanitized captures and session handoff | Ephemeral, never authoritative |

Keep workplace data in its approved environment. The workspace must sit outside every Git checkout. The scaffolder refuses a destination that has a `.git` file or directory in any ancestor, including through a junction or symlink. Stop on denied access; do not retry authentication or authorization failures.

## 1. Seed read-only from ADO

Confirm local syntax with `az boards work-item show --help` and authenticate using the employer-approved interactive method; never pass or print a PAT. The ID below is synthetic.

```powershell
$task = ./FUNDAMENTALS/New-TaskWorkspace.ps1 -WorkItemId 4242 -FromAzCli
$task | Format-List
```

`-FromAzCli` runs one bounded `az boards work-item show --id 4242 --output json --only-show-errors`. It keeps only `id`, `System.WorkItemType`, `System.State` and `System.Title`, never installs the extension and withholds CLI output on failure. Add `-Organization 'https://dev.azure.com/<organization>'` when no default is configured. Without `az`, pass `-Title` instead. The default root is `$HOME/work-tasks`; choose another folder outside Git with `-Root`.

Expect `ADO-4242/` holding `notes.md`, `summary.md`, `before/`, `after/` and `evidence/`. Rerunning is safe: an existing `notes.md` and `summary.md` are kept and `az` is not called again. A fresh session reruns the command for the paths, then reads **Session handoff** in `notes.md` first. `-Force` replaces both files. Fill in the acceptance question and target repos and DBs once.

## 2. Explore and capture before -> after

Log each run in `notes.md` as it happens: hypothesis, command, duration, row count, `TraceId` and artifact path. Hold role, fixture, parameters and time window constant. Capture `before/` first, then repeat the identical command into `after/`.

```powershell
./FUNDAMENTALS/Get-Preflight.ps1 -Path (Read-Host 'Absolute target repository path') | ConvertTo-Json |
    Set-Content -LiteralPath (Join-Path $task.BeforeDir 'preflight.json')
./OBSERVABILITY/Read-HarTrace.ps1 -Path (Read-Host 'Absolute reviewed HAR path') | ConvertTo-Json -Depth 20 |
    Set-Content -LiteralPath (Join-Path $task.BeforeDir 'har-trace.json')
node ./UI/Playwright/discover.mjs --url (Read-Host 'Approved Dev/QA page URL') --headed --browser msedge --allow-read-only-post --output (Join-Path $task.BeforeDir 'discovery.json')
```

Use the offline HAR reader for Production captures and the headed Playwright mode only in Dev/QA, as [safe discovery](discover-data-flow.md) describes. Check a token's audience, scope and expiry with [Read-Jwt.ps1](../FUNDAMENTALS/README.md#inspect-a-jwt-offline) and record the claims summary, never the token. Add each located file under Candidate touchpoints as `repo -> path/to/file.ext:Lstart-Lend`.

For a stored procedure or query, use the approved SQL client in Dev/QA with fixed sanitized parameters. Read the body first and run a procedure that writes only where its owner approves. SQL Server example with synthetic names:

```sql
SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.usp_GetOrderSummary'));  -- save as before/usp_GetOrderSummary.sql
SET STATISTICS TIME, IO ON;
EXEC dbo.usp_GetOrderSummary @OrderId = N'order-7';               -- record elapsed ms, logical reads and row count
```

Read exact line ranges from zero-context hunks. In the target checkout use `git diff -U0 <base>...HEAD`. Captured definitions compare anywhere:

```powershell
git diff --no-index -U0 -- (Join-Path $task.BeforeDir 'usp_GetOrderSummary.sql') (Join-Path $task.AfterDir 'usp_GetOrderSummary.sql')
```

`@@ -41 +40,3 @@` means base line 41 became head lines 40 to 42, cited as `path/to/file.ext:L40-L42`. A `+` count of 0 is a pure deletion, so cite the base range. With `--no-index`, exit code 1 means the files differ, not that the command failed.

## 3. Distill into summary.md

- Promote only hypotheses marked `Confirmed` or `Refuted`, each with its command or artifact. `Testing` rows stay in `notes.md`.
- Give every observation an `E#` row under Observed facts with its command, artifact file, `TraceId`, HTTP status, SQL/SP metric or test count. Anything without one goes under Inferred / untested risks with an owner.
- Add one block per hunk under Code and configuration changes with `path/to/file.ext:Lstart-Lend`, Before, After and the verifying check.
- Sanitize as you distill. Tokens, private URLs, personal data and raw payloads stay out. Do not paste `notes.md` wholesale.

```powershell
Select-String -LiteralPath $task.SummaryPath -Pattern '<[^<>]+>|\[E#\]'
```

Expect no matches outside your own snippets. A leftover placeholder marks a claim that still lacks evidence.

## 4. Review, then update ADO and the PR by hand

Re-read the ticket so the summary answers its current state, then preview exactly what will be posted.

```powershell
az boards work-item show --id 4242 --output json --only-show-errors | ConvertFrom-Json |
    Select-Object id, rev, @{ n = 'State'; e = { $_.fields.'System.State' } }
```

```powershell
$summary = Get-Content -LiteralPath $task.SummaryPath -Raw
[regex]::Match($summary, '(?ms)^## Executive summary \(ADO-ready\)\s*?\r?\n(.*?)(?=^## )').Groups[1].Value.Trim()
```

A person checks the preview against the Evidence tables, then pastes it into the ADO discussion and the PR description. Never post to ADO, create or update a PR, or change ticket state without explicit human review and approval. If your team posts from a terminal, a person types the write command after `az boards work-item update --help` confirms local syntax.

When the re-read state shows the ticket closed, mark the folder archived and delete it when your retention policy allows. ADO and the PR remain the record.

```powershell
Rename-Item -LiteralPath $task.TaskRoot -NewName "$(Split-Path $task.TaskRoot -Leaf).archived"
```

A completed funnel establishes one cited summary whose claims trace to commands and artifacts, plus a workspace a fresh session can resume. It does not establish that the evidence is complete, that untested consumers are safe or that anything was posted. Posting remains a human decision.
