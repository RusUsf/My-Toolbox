# Healthy Code Refactoring & First-Class Adoption Plan

Plan baseline captured `2026-12-18` against commit `a8d6ac8` (`8` commits, `112/149` searchable files). Grounded in Adam Tornhill's Behavioral Code Analysis (*Prioritizing Technical Debt as If Time & Money Matters*, Tornhill & Borg's *Code Red* 2022 study, and Hindle et al. 2008 indentation complexity).

## 1. Objective & Design Principles

Make **Healthy Code** a first-class, enforced engineering standard in `My-Toolbox`—both for maintaining this repository and as a portable, read-only CLI diagnostic for external work repositories under [AGENTS.md](../AGENTS.md).

1. **Prioritize by Hotspot (`Complexity × Churn`), Not Static Noise:** Technical debt only bleeds time and defects where developers actively edit code. Refactor active hotspots and complex core tooling first; keep stable, dormant synthetic target fixtures untouched until a task modifies them.
2. **Design for Human Working Memory (~4 Stateful Chunks) & Agent Context Budgets:**
   - **Flat control flow:** Use early-return guard clauses instead of nested `if/else/try/switch` pyramids ("Bumpy Roads").
   - **High cohesion, small units:** Keep each script and function focused on one responsibility so humans and approved work agents (Cursor, Grok) never load 400 unrelated lines to make a 5-line change.
   - **Explicit inputs, isolated scopes:** Pass dependencies as parameters. Never rely on caller dynamic scoping or shared mutable test-script globals.
3. **100% Native, Offline, Work-Safe Tooling:** No third-party SaaS uploads, external binaries, or unapproved AI tools. Measure Code Health and Git Hotspots strictly with PowerShell 7 (including the built-in PowerShell AST parser) and native `git log`.
4. **Preserve Every Existing Contract & Repo Budget:** Keep CLI flags, output object schemas, exit codes, redaction guarantees, and repo ceilings intact (`AGENTS.md <= 35` lines, `README.md <= 110` lines, `rg --no-config --files < 150` searchable files).

---

## 2. Target Code Health Thresholds ("Healthy Code Contract")

| Biomarker | Healthy ("Green") Target | Warning ("Yellow") | Unhealthy ("Red" Gate Failure) | Enforcement Mechanism |
| --- | --- | --- | --- | --- |
| **File Size (`CodeLines`)** *(non-blank, non-comment)* | `<= 150` lines | `151–200` lines | `> 200` lines | Automated check in `tests/Core.Tests.ps1` |
| **Function / Scriptblock Size** | `<= 40` lines | `41–60` lines | `> 60` lines (*Brain Method*) | PowerShell AST + brace scanner in `FUNDAMENTALS/Get-CodeHealth.ps1` |
| **Max Nesting Depth** *(4-space indentation units inside functions)* | `<= 3.0` | `3.5–4.0` | `> 4.0` (*Nested Complexity*) | Hindle indentation metric in `FUNDAMENTALS/Get-CodeHealth.ps1` |
| **Parameter Count** | `<= 5` params | `6` params | `> 6` params | PowerShell AST / signature check |
| **Implicit Caller-Scope Reads (`.ps1`)** | `0` undeclared parent-scope variables | — | `>= 1` hidden scope dependency | PowerShell AST variable-scope check |
| **Dormant Fixture Allowlist** | Documented & `Commits == 1` | Touched (`Commits >= 2`) | Modified without paying down debt | Git churn check triggers "Refactor-on-Touch" |

---

## 3. Baseline Repository Audit

### Observed Facts (`HEAD` `a8d6ac8`)

Measured across all tracked `.ps1`, `.cs`, `.mjs`, and `.js` files using `git log --name-only` commit counts and 4-space normalized indentation (`Hotspot = TotalIndent × Commits`):

| File | Commits | Lines | CodeLines | TotalIndent | MaxDepth | Hotspot | Observed Biomarkers | Planned Disposition |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| [tests/Core.Tests.ps1](../tests/Core.Tests.ps1) | **3** | 448 | 423 | 489.0 | **6.0** | **1467.0** | *Brain Script*, *Low Cohesion* (9 domains in 1 scope), manual env/function cleanup | **Phase 2 — Split & isolate** |
| [UI/Playwright/server.mjs](../UI/Playwright/server.mjs) | **3** | 175 | 168 | 148.5 | 2.5 | **445.5** | High churn; mixes 65-line OpenAPI literal, HTML fixtures, cursor codec, and HTTP router | **Phase 4 — Separate fixtures from router** |
| [FUNDAMENTALS/Get-Preflight.ps1](../FUNDAMENTALS/Get-Preflight.ps1) | 1 | 258 | 249 | 440.8 | **6.0** | 440.8 | *Bumpy Road* in `Read-Workspace` / `Test-NodeManifest`; implicit dynamic-scope reads (`$toolVersions`, `$ancestors`) | **Phase 3 — Flatten & pass explicit inputs** |
| [FUNDAMENTALS/New-TaskWorkspace.ps1](../FUNDAMENTALS/New-TaskWorkspace.ps1) | 1 | 195 | 160 | 208.0 | **5.0** | 208.0 | 72-line `Get-AdoWorkItemMetadata` mixing process I/O, timeout handling, and stderr classification | **Phase 3 — Extract process & classifier helpers** |
| [tests/Playwright.Tests.ps1](../tests/Playwright.Tests.ps1) | **3** | 51 | 46 | 61.0 | 3.0 | 183.0 | High churn, already compact and flat | **Healthy — Guard with gate** |
| [APIs/Postman/Sync-Postman.ps1](../APIs/Postman/Sync-Postman.ps1) | 1 | 94 | 92 | 174.0 | **4.0** | 174.0 | 60-line nested `foreach` mixing `-Download`, dry-run plan, `Create`, and `Update` | **Phase 3 — Extract per-resource sync helpers** |
| [APIs/Gateway/lab.mjs](../APIs/Gateway/lab.mjs) | 1 | 190 | 179 | 173.5 | 2.5 | 173.5 | 115-line `startLab()` closure bundling IdP, backend, JWT verifier, and gateway proxy | **Phase 4 — Split factory helpers** |
| [CONTAINERS/Docker/Test-DockerFlow.ps1](../CONTAINERS/Docker/Test-DockerFlow.ps1) | 1 | 138 | 127 | 148.0 | 3.0 | 148.0 | Single 110-line procedural `try` block running 6 verification stages sequentially | **Phase 4 — Extract named stage assertions** |
| [APIs/OpenAPI/contract.mjs](../APIs/OpenAPI/contract.mjs) | 1 | 180 | 168 | 143.0 | 2.5 | 143.0 | Dense one-line branches in `diffSpecs` and `compareSchema` | **Phase 4 — Split param/body/response diff helpers** |
| [OBSERVABILITY/Read-HarTrace.ps1](../OBSERVABILITY/Read-HarTrace.ps1) | 1 | 103 | 94 | 131.0 | 3.0 | 131.0 | Clean helper decomposition; minor nested loop in `Get-TraceId` | **Healthy — Keep (touch only if edited)** |
| [FUNDAMENTALS/Read-Jwt.ps1](../FUNDAMENTALS/Read-Jwt.ps1) | 1 | 83 | 73 | 122.0 | 3.0 | 122.0 | Focused single responsibility, clear redaction boundary | **Healthy — Reference example** |
| [OBSERVABILITY/Grafana/Test-Grafana.ps1](../OBSERVABILITY/Grafana/Test-Grafana.ps1) | 1 | 114 | 110 | 98.0 | 3.0 | 98.0 | Mixes `gcx` env isolation, dashboard contract assertion, and frame-to-row pivoting | **Phase 4 — Extract frame & contract helpers** |
| [OBSERVABILITY/Request-Logs/Find-Request.ps1](../OBSERVABILITY/Request-Logs/Find-Request.ps1) | 1 | 27 | 27 | 29.0 | 3.0 | 29.0 | Small, cohesive, single-purpose pipeline | **Healthy — Reference example** |
| [tests/Test-Examples.ps1](../tests/Test-Examples.ps1) | **3** | 21 | 17 | 14.0 | 3.0 | 42.0 | Already refactored into a thin suite router in commit `80f1024` | **Healthy — Reference example** |
| `APIs/Postman/HospitalLab/Controllers/*Controller.cs` (6 files, e.g., [DoctorController.cs](../APIs/Postman/HospitalLab/Controllers/DoctorController.cs)) & [HospitalContext.cs](../APIs/Postman/HospitalLab/Models/HospitalContext.cs) | 1 | 123 / 150 | 100 / 118 | 242.0 / 320.0 | **5.0** / 4.0 | 242.0 / 320.0 | 6× scaffolded EF CRUD clones, **zero post-release churn** | **Phase 5 — Dormant fixture (do not refactor unless touched)** |

### Inferred & Untested Areas

- **Short Git history in `My-Toolbox`:** With `8` single-author commits, commit counts here under-sample long-term churn and cannot exercise multi-author fragmentation. Multi-author fragmentation and `-Since` windowing in `FUNDAMENTALS/Get-CodeHealth.ps1` must be verified against synthetic multi-author temporary Git repositories during Phase 1 testing.
- **Searchable file budget (`< 150`):** Currently `112` files (`113` including this plan). All phases below add at most `8` tracked files (`~121/149`), keeping a `28+` file safety buffer.

---

## 4. Phased Implementation Plan

Each phase ships as a self-contained, behavior-preserving slice verified with [TEMPLATES/change.md](../TEMPLATES/change.md) (baseline $\rightarrow$ red/failing check $\rightarrow$ green implementation $\rightarrow$ regression suite).

### Phase 1: Native Code Health & Hotspot CLI (`FUNDAMENTALS/Get-CodeHealth.ps1`)

Build a read-only PowerShell 7 analyzer that works both as `My-Toolbox`'s internal quality gate and as a Step-0 companion to [FUNDAMENTALS/Get-Preflight.ps1](../FUNDAMENTALS/Get-Preflight.ps1) on external work repositories.

- **Inputs:**
  - `-Path <string>` (defaults to `.`), `-Since <string>` (optional `git log --since`, e.g., `'6 months ago'`), `-Top <int>`, `-IncludeDormant`, `-Strict`, `-AllowlistPath <string>`.
- **Measurements returned per tracked code file (structured `[pscustomobject]`):**
  - `File`, `Language`, `Commits`, `DistinctAuthors`, `CodeLines`, `TotalIndent`, `MaxDepth`, `MaxFunctionLines`, `ImplicitScopeReads` (via `[System.Management.Automation.Language.Parser]::ParseFile` on `.ps1`), `HotspotScore`, `HealthBand` (`Healthy`, `Warning`, `Unhealthy`, `DormantFixture`), and `Findings`.
- **Safety & compliance rules:**
  - Strictly read-only (`git -C $Path log` and file reads only); honors `.gitignore` / `git ls-files` and excludes `bin/`, `obj/`, `node_modules/`, `output/`, `TestResults/`.
  - Never emits author emails or commit messages by default (`DistinctAuthors` emits an integer count only, preventing PII leakage in workplace evidence).
  - Preserves exit codes: exits `0` in discovery mode, nonzero if `git` fails on an invalid repo or when `-Strict` encounters an unallowlisted `Unhealthy` file.
- **Verification:** Offline fixture tests using a disposable temporary Git repo with synthetic multi-author commits, a known `MaxDepth > 4` "Bumpy Road" fixture, and a dynamic-scope leak fixture.

### Phase 2: Decompose Hotspot #1 ([tests/Core.Tests.ps1](../tests/Core.Tests.ps1))

Eliminate the 448-line shared-scope monolith (`Hotspot: 1467.0`) while keeping `pwsh -NoProfile -File ./tests/Test-Examples.ps1` fast, offline, and CLI-identical.

- **Target structure (`+5` files, well within the `149`-file shield):**
  - `tests/Core/TestHarness.ps1` (`~45` lines): `Invoke-CoreCheck`, `Use-SavedEnv`, and `Use-TempDirectory` helpers so every check runs in a child scriptblock scope with automatic variable, function (`fake-gcx`), env-var, and temp-file teardown.
  - `tests/Core/Fundamentals.Tests.ps1`: Offline `Read-Jwt.ps1`, `FUNDAMENTALS/README.md` JSON comparison blocks, and `RECIPES/pwsh-profile.md` syntax/agent-guard checks.
  - `tests/Core/Observability.Tests.ps1`: `Read-HarTrace.ps1`, `Find-Request.ps1`, `Test-Panel.ps1`, and `Test-Grafana.ps1` (`Offline` + `fake-gcx` `Local` mode).
  - `tests/Core/PreflightAndWorkspace.Tests.ps1`: `Get-Preflight.ps1` and `New-TaskWorkspace.ps1` fixture suites.
  - `tests/Core/Governance.Tests.ps1`: `AGENTS.md` / `README.md` line budgets, relative Markdown link resolver (expanded to cover `PLANS/*.md`), `.ignore` search shield, and the new `Get-CodeHealth.ps1 -Strict` gate (wired in Phase 6).
  - [tests/Core.Tests.ps1](../tests/Core.Tests.ps1) (`~25` lines): Dot-sources `TestHarness.ps1` and runs each `tests/Core/*.Tests.ps1` suite in deterministic order.
- **Success criteria:** Every file in `tests/Core/` has `CodeLines <= 150`, `MaxDepth <= 3.0`, zero leaked top-level variables/functions, and identical `PASS ...` output lines.

### Phase 3: Refactor Complex PowerShell Tooling (`FUNDAMENTALS/` & `APIs/Postman/`)

Bring every active PowerShell script within `CodeLines <= 180`, `MaxFunctionLines <= 40`, `MaxDepth <= 3.0`, and `0` implicit caller-scope reads.

1. **[FUNDAMENTALS/Get-Preflight.ps1](../FUNDAMENTALS/Get-Preflight.ps1) (`258` lines, `MaxDepth 6.0` $\rightarrow$ `<= 3.0`):**
   - Pass `[hashtable]$ToolVersions` explicitly to `Test-NodeManifest` and `[string[]]$Ancestors` explicitly to `Test-Sources` (removing hidden coupling to `Read-Workspace` locals).
   - Extract pure `Resolve-EngineStatus` with flat early-return guard clauses.
   - Split `Read-Workspace` (`61` lines, depth `6.0`) into `Get-WorkspaceManifests` (stack-based directory walk) and `Test-ManifestEntry` (dispatch to `Test-GlobalJson`, `Test-NodeManifest`, `Test-Project`).
   - Add direct unit checks in `tests/Core/PreflightAndWorkspace.Tests.ps1` verifying `Resolve-EngineStatus` and `Test-NodeManifest` work independently of `Read-Workspace`.
2. **[FUNDAMENTALS/New-TaskWorkspace.ps1](../FUNDAMENTALS/New-TaskWorkspace.ps1) (`195` lines, `MaxDepth 5.0` $\rightarrow$ `<= 3.0`):**
   - Split `Get-AdoWorkItemMetadata` (`72` lines) into `Invoke-AzWorkItemShow` (bounded process execution + pipe drain) and `Get-SanitizedAzFailure` (pure regex classification of stderr without leaking tokens/URLs).
   - Flatten `Find-GitCheckout` link-target resolution into a small `Resolve-DirectoryTarget` guard helper.
3. **[APIs/Postman/Sync-Postman.ps1](../APIs/Postman/Sync-Postman.ps1) (`94` lines, `MaxDepth 4.0` $\rightarrow$ `<= 2.5`):**
   - Extract `Export-PostmanResource` (`-Download` branch), `Get-PostmanSyncAction` (drift/identity guard clauses returning `Create`, `Update`, or `Unchanged`), and `Invoke-PostmanSyncAction` (`-Apply` execution), shrinking the main loop to `~15` flat lines.

### Phase 4: Modularize High-Churn & Multi-Concern Lab Scripts (`UI/`, `APIs/`, `OBSERVABILITY/`, `CONTAINERS/`)

Target files with high churn (`Commits == 3`) or monolithic procedural functions (`> 60` lines) without altering lab behavior or ports.

1. **[UI/Playwright/server.mjs](../UI/Playwright/server.mjs) (`Hotspot #2: 445.5`, `3` commits):**
   - Extract static fixtures (`openapi`, `discoveryHtml`, seeded `orders` factory) into `UI/Playwright/fixtures.mjs` so route-logic edits no longer churn contract/HTML literals.
   - Split the HTTP request listener into flat route handlers (`handlePatchOrder`, `handleListOrders`, `handleGetOrder`) with `MaxDepth <= 2.0`.
2. **[APIs/Gateway/lab.mjs](../APIs/Gateway/lab.mjs) (`190` lines) & [APIs/OpenAPI/contract.mjs](../APIs/OpenAPI/contract.mjs) (`180` lines):**
   - In `lab.mjs`, extract `createIdpServer`, `createBackendServer`, and `verifyBearerToken` out of the 115-line `startLab` closure (`MaxFunctionLines <= 40`).
   - In `contract.mjs`, split `diffSpecs` (`45` dense lines) into `diffParameters`, `diffRequestBody`, and `diffResponses` with early-continue guards.
3. **[OBSERVABILITY/Grafana/Test-Grafana.ps1](../OBSERVABILITY/Grafana/Test-Grafana.ps1) & [CONTAINERS/Docker/Test-DockerFlow.ps1](../CONTAINERS/Docker/Test-DockerFlow.ps1):**
   - In `Test-Grafana.ps1`, extract `Assert-LabDashboardContract` and `ConvertFrom-GrafanaFrame`.
   - In `Test-DockerFlow.ps1`, extract `Assert-LoopbackOnlyConfig`, `Assert-DataApiUnpublished`, and `Assert-CorrelatedHops` while keeping the top-level `try / catch / finally` Compose teardown unchanged.

### Phase 5: Dormant Synthetic Fixture Policy ("Refactor-on-Touch")

Apply Tornhill's ROI rule explicitly so engineering effort is never wasted on zero-churn synthetic targets:

- **Allowlisted Dormant Fixtures (`FUNDAMENTALS/code-health-allowlist.json` or inline manifest):**
  - `APIs/Postman/HospitalLab/Controllers/*Controller.cs` (6 EF-scaffolded CRUD controllers) and [APIs/Postman/HospitalLab/Models/HospitalContext.cs](../APIs/Postman/HospitalLab/Models/HospitalContext.cs).
- **Automated Trigger Rule:**
  - `Get-CodeHealth.ps1 -Strict` permits allowlisted dormant fixtures **only while their behavioral churn stays at baseline (`Commits == 1`)**.
  - If a future commit modifies any allowlisted file (`Commits > 1`), the gate flips to `Warning`/`Unhealthy` and requires paying down duplication/nesting in the touched controller as part of that change.

### Phase 6: Elevate "Healthy Code" to First-Class Repo Governance & Playbook Workflow

Wire Code Health permanently into daily agent instructions, test gates, change evidence, and external-repo onboarding:

1. **Automated CI / Local Gate (`tests/Core/Governance.Tests.ps1`):**
   - Run `./FUNDAMENTALS/Get-CodeHealth.ps1 -Strict` during `pwsh -NoProfile -File ./tests/Test-Examples.ps1` so regressions in nesting depth (`> 4.0`), file size (`> 200` `CodeLines`), function size (`> 60` lines), or hidden `.ps1` dynamic-scope reads fail fast in `< 1` second.
2. **Agent Rules ([AGENTS.md](../AGENTS.md) — stays within `<= 35` line budget, `~22/35` lines):**
   - Add a concise Code Health rule: run `Get-CodeHealth.ps1` alongside `Get-Preflight.ps1` during Step-0 discovery on target repos; focus refactoring on high-churn hotspots; keep functions `<= 40` lines, nesting `<= 3`, and inputs explicit.
3. **Router & Recipe ([README.md](../README.md) `~66/110` lines + `RECIPES/healthy-code-triage.md`):**
   - Add one row to `README.md`'s `I want to…` table pointing to `RECIPES/healthy-code-triage.md` and `FUNDAMENTALS/Get-CodeHealth.ps1`.
   - Document a work-safe workflow for triaging an external corporate repo (`git log` window + hotspot ranking + before/after biomarker evidence) before estimating or editing an ADO work item.
4. **Evidence Templates ([TEMPLATES/change.md](../TEMPLATES/change.md) & [TEMPLATES/task-notes.md](../TEMPLATES/task-notes.md)):**
   - Add a `Code health & hotspot delta` row (`Commits/window`, `CodeLines`, `MaxDepth`, `MaxFunctionLines` Before $\rightarrow$ After) so maintainability impact is recorded as observed evidence alongside functional tests.

---

## 5. Verification & Budget Accounting

### File & Line Budget Projection

| Guardrail | Current (`a8d6ac8`) | Projected After All 6 Phases | Hard Ceiling ([tests/Core.Tests.ps1](../tests/Core.Tests.ps1)) |
| --- | ---: | ---: | ---: |
| `AGENTS.md` lines | `19` | `~22` | `35` |
| `README.md` lines | `64` | `~66` | `110` |
| Searchable files (`rg --no-config --files`) | `112` (`113` with this plan) | `~121` | `149` (`< 150`) |

### Phase Gate Commands

Run the narrowest affected suite during each phase, and run `-All` once before completing Phase 6:

```powershell
# Phase 1, 2, 3, 6 (fast offline Core suite + Code Health self-check)
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite Core

# Phase 3 & 5 (Postman + HospitalLab suites)
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite Postman,HospitalLab

# Phase 4 (lab suites touched)
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -Suite OpenAPI,Gateway,Playwright,Docker

# Final repository verification
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
```
