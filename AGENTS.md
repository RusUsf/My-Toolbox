# Working with this toolkit

**Work machines** Only Cursor and Grok are approved AI tools. Use the existing approved environment. Treat this repo as reference only. Never replicate a personal agent setup or install, configure, authenticate or launch other AI tools. Skip profile edits and agent setup unless explicitly requested for an approved tool or shell feature.

**External-repo reference mode** Treat this playbook as patterns, not gospel. Follow the target repo's instructions. Run Step 0 preflight against its path and inspect entrypoints, dependencies, authentication and CI read-only. Use its native stack, test runner, approved tooling and sandbox. Match UI and CLI scope, check positive and negative cases, and retain sanitized structured evidence. Home-lab dependencies and verification commands apply only to this toolkit.

- Start at [README.md](README.md). Treat the roadmap as planned work. Prefer the native CLI and inspect local help before assuming options exist.
- State the question and expected observation. Use PowerShell 7 with explicit paths from the repository root. Never install packages or tools or alter shell profiles silently without confirmation. During teardown stop disposable containers, processes and volumes only; keep installed tools and cached Docker images.
- For investigations, default to bounded read-only operations. Confirm the intended environment and scope before live work. Keep changes separate from discovery. Do not retry 401 or 403 against a denied resource; during multi-project discovery, record skipped 403 boundaries and continue across accessible projects and repositories. Retry only transient failures for safe operations with a finite limit.
- Match the UI scope, time window, filters and pagination. Return structured data when possible. Preserve exit status and distinguish empty results from failed requests.
- Use synthetic examples here. Keep workplace data in its authorized environment. Sanitize evidence before sharing. Never include tokens, private URLs, personal data or raw corporate payloads.
- For a change, use [the evidence template](TEMPLATES/change.md). Capture baseline, failing test, passing test, regressions and consumer impact. Report observed facts separately from inference and untested areas.
- Run `pwsh -NoProfile -File ./tests/Test-Examples.ps1` after changing examples. Report exactly what ran. A fixture test establishes local behavior only.

## Context budget

- **Router -> leaf** Read the `I want to…` table in [README.md](README.md) first. Then open only the script, recipe or lab folder the task targets. Never pre-read unrelated labs.
- **Scoped search only** In this repo `.ignore` shields generated and dependency folders. In external target repos, use bounded `git ls-files` or `rg` from the target root, excluding `bin/`, `obj/` and `node_modules/`, to locate unknown routes or handlers; then narrow to the owning folder.
- **Fast iteration** While editing, run only the touched module's check or `./tests/Test-Examples.ps1 -Suite <name>`. Run `-All` once at final verification.
