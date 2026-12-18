# My-Toolbox

A CLI-first field guide for engineers and their agents. Start with a question you can answer in a UI. Reproduce the answer at the command line, inspect the underlying data, and record enough evidence for someone else to verify it.

## Take the playbook to work

In PowerShell 7, clone the standalone playbook from its approved remote and disable pushes from the work-laptop copy.

```powershell
$repo = Read-Host 'My-Toolbox Git URL'
git clone $repo My-Toolbox
Set-Location ./My-Toolbox
git remote set-url --push origin DISABLED
pwsh -NoProfile -File ./tests/Test-Examples.ps1
./FUNDAMENTALS/Get-Preflight.ps1 -Path (Read-Host 'Absolute target repository path')
```

At work, use only Cursor or Grok. Point the agent at [AGENTS.md](AGENTS.md) as a reference for the target repository. Leave the shell profile and agent setup unchanged by default.

## Start here

From the repository root in PowerShell 7, follow one synthetic request through a gateway and API.

```powershell
./OBSERVABILITY/Request-Logs/Find-Request.ps1 -TraceId demo-42
```

Expect two events. The gateway took 125 ms and the API took 110 ms. [Investigate the timeline](OBSERVABILITY/Request-Logs/README.md) before drawing conclusions about the other 15 ms.

| I want to… | Start with |
| --- | --- |
| Organize my work workspace and start or resume a task | [New workspace onboarding](RECIPES/new-workspace-onboarding.md) |
| Check a checkout for missing tools, runtimes and busy ports | [PowerShell preflight](FUNDAMENTALS/README.md#step-0--read-only-preflight) |
| Set up my work terminal, shortcuts and optional Cursor launcher | [PowerShell 7 profile](RECIPES/pwsh-profile.md) |
| Build, configure and test a collection from a spec or route | [Postman CLI home lab](APIs/Postman/README.md) |
| Govern an OpenAPI contract and deliver Data API + BFF work in parallel | [Spec-first OpenAPI lab](APIs/OpenAPI/README.md) · [parallel delivery recipe](RECIPES/spec-first-parallel-delivery.md) |
| Run the existing Hospital controllers through Postman | [Hospital lab, CLI and desktop](APIs/Postman/HospitalLab/README.md) |
| Test a field or interactive flow in the browser and diagnose a failing response from the trace CLI | [Standalone Playwright lab](UI/Playwright/README.md) |
| Filter structured data and reuse the result | [PowerShell, JSON and HTTP](FUNDAMENTALS/README.md) |
| Inspect JWT claims and trace IdP-to-gateway trust or shaping | [OIDC + declarative gateway lab](APIs/Gateway/README.md) |
| Investigate one request in a UI and a shell | [Request logs](OBSERVABILITY/Request-Logs/README.md) |
| Explain why a Grafana panel hides an error and verify its CSV | [Grafana and PowerShell](OBSERVABILITY/Grafana/README.md) |
| Investigate one dashboard and correlate metrics, logs and traces with gcx | [Grafana CLI troubleshooting](OBSERVABILITY/Grafana/CLI.md) |
| Discover browser-to-data flow without emitting payloads | [Safe solo discovery recipe](RECIPES/discover-data-flow.md) · [offline HAR reader](OBSERVABILITY/Read-HarTrace.ps1) |
| Trace a hidden multi-tier request and master Compose diagnostics | [Docker and Compose lab](CONTAINERS/Docker/README.md) |
| Prove a new response field works from C# to the browser | [Data API field recipe](RECIPES/add-response-field.md) |
| Work one ADO task from local evidence to one reviewed summary | [ADO task workflow](RECIPES/ado-task-workflow.md) · [task notes template](TEMPLATES/task-notes.md) |
| Decide what to learn next | [Roadmap](ROADMAP.md) |
| Document a tool or report a change | [Technology template](TEMPLATES/technology.md) · [Evidence template](TEMPLATES/change.md) |
| Delegate an investigation | [Agent instructions](AGENTS.md) |

## Verify and contribute

```powershell
pwsh -NoProfile -File ./tests/Test-Examples.ps1
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite Gateway
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
```

The first command runs the fast `Core` suite: fixtures, the AGENTS.md and README.md line budgets and the `.ignore` search shield. `-Suite` runs only the named suite (`Core`, `OpenAPI`, `Playwright`, `Docker`, `Gateway`, `Postman` or `HospitalLab`) while you iterate on one module. Inside pwsh it also takes a list such as `-Suite Core,OpenAPI`. `-All` runs every suite where checked out. It reports absent labs as skipped and fails on missing dependencies for included labs. It never installs packages or browsers or publishes collections.

Use synthetic data. Keep employer profiles, endpoints, proprietary contracts, raw logs and credentials outside this repository. Share selected reviewed examples with agents.

Document native operations first. Add reusable scripts where repetition or error handling justifies them. Record the command, tool version, scope, expected output and limitations with each verification.
