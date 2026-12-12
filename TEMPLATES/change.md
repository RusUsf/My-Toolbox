# ADO-<WorkItemId> <Title>

Evidence record created <CreatedUtc>. The executive summary pastes unchanged into the ADO work-item discussion or PR description. **Evidence rule** Every claim cites an `[E#]` row holding an observed command, artifact file, `TraceId`, HTTP status, SQL/SP metric or test count. A claim without one moves to Inferred / untested risks.

## Executive summary (ADO-ready)

- **Symptom / impact** <who saw what, where and how often> `[E#]`
- **Verified root cause** <cause and the observation that ruled out alternatives> `[E#]`
- **Change** <what changed> in `path/to/file.ext:Lstart-Lend`
- **Proof** <visible before -> after example with status, metric or test count> `[E#]`
- **Remaining risk & owner** <untested area, owner, rollback action and next decision>

## Evidence

### Observed facts

| ID | Observed fact | Command, artifact file, `TraceId`, HTTP status, SQL/SP metric or test count | UTC |
| --- | --- | --- | --- |
| E1 | | | |

### Inferred / untested risks

| Inference or untested area | Why it is not an observed fact | Owner and next check |
| --- | --- | --- |
| | | |

## Code and configuration changes

One block per hunk, for stored procedures, gateway configuration, C# and UI files alike. Cite the repo-relative path and exact line range as `path/to/file.ext:Lstart-Lend`, read from `git diff -U0 <base>...HEAD`. Use head lines, or base lines for a deletion.

### 1. `path/to/file.ext:Lstart-Lend`

- **Before** <behavior, or the shortest snippet that shows it>
- **After** <behavior, or the shortest snippet that shows it>
- **Why / verifying check** <reason> · <command and observed result> `[E#]`

## Reproduction record

Question and acceptance criteria • environment and role • fixture • request and route • source and consumer owners

| Evidence | Before | After |
| --- | --- | --- |
| UTC, base and head commit, deployed build, flags | | |
| OpenAPI schema and gateway mapping | | |
| HTTP status, sanitized body, trace ID | | |
| SQL/SP duration, row count and definition artifact | | |
| UI text and screenshot | | |
| Logs, errors and timing sample size | | |

## Checks

Use Passed, Failed, Blocked or Not run. Include command, version, count and sanitized artifact link for each result.

| Check | Expected | Observed and evidence | Status |
| --- | --- | --- | --- |
| Baseline suite | | | Not run |
| Red test and failure reason | | | Not run |
| Green handler and serialized response | | | Not run |
| Full regression suite | | | Not run |
| Swagger and Postman | | | Not run |
| Playwright and fallback | | | Not run |
| Source and gateway | | | Not run |
| Old client with new API | | | Not run |
| New client with old API | | | Not run |

Record unknown consumers, owner, rollout conditions, rollback action and decision. Keep private evidence in its authorized workspace.
