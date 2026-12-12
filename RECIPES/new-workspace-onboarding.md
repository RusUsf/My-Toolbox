# Onboard a work agent in a new workspace

**Question** What can we verify today with the access we already have?

**Expected result** A short report with evidence, unknowns and one reproducible next step. A source-only assessment is useful even when nothing runs locally.

## Give Cursor or Grok this prompt

> Use My-Toolbox as a reference. Read its AGENTS.md and follow RECIPES/new-workspace-onboarding.md. My target is the current work repository. Use the assigned task if available. Start with local, read-only discovery. Follow the target repository's instructions. Return the onboarding report in chat and stop before implementation. Leave files, profiles, tools, accounts and remote systems unchanged.

## 1. Establish scope

- Confirm the work checkout from the current folder and its instructions. If several repositories are open and the target is unclear, ask which one. Never assume the toolbox is the target.
- Use only the approved Cursor or Grok environment. Skip personal setup, CLI installation, sign-in and profile changes. Keep workplace findings in the authorized workspace.
- Read the target's agent instructions, README and contribution guide. Identify restrictions on commands, data and environments before proceeding.
- Follow [Step 0](../FUNDAMENTALS/README.md#step-0--read-only-preflight) against the target path if local reference scripts are allowed. Otherwise use approved native equivalents and record what you could not check. A detected tool proves local presence only.

## 2. Map one path through the existing system

Start with the task's visible behavior. Without a task, choose one documented example with an existing test. Use a bounded tracked-file search, excluding generated and dependency folders. Narrow to the owning component.

1. Find the entry point, relevant handler and nearest test or fixture. Cite relative paths. Mark any missing connection as unknown.
2. Compare the documented build and test commands with manifests and CI definitions. Record the working directory, runtime, prerequisites and smallest relevant test command. Label commands **documented** until actually run.
3. Identify dependencies on services, identity, configuration and test data by purpose only. Never print secret values, private URLs or raw payloads.
4. Check for existing scripts, fixtures and team runbooks before proposing new tooling. Do not copy home-lab dependencies or assume the employer uses this toolkit's stack.

## 3. Return this report and stop

Fill the table from available evidence. Use **verified**, **unknown** or **blocked** for each specific action. Split rows when permissions differ. A documented pipeline does not establish permission to run it. Leave remote access unknown unless existing evidence establishes it.

| Capability | Status | Evidence or missing prerequisite | Next useful check |
| --- | --- | --- | --- |
| Read source and locate the owning component | | | |
| Build locally and run a focused test | | | |
| Reproduce through the UI or API | | | |
| Inspect logs, traces or approved data views | | | |
| Read task details, CI results and review rules | | | |

Finish with three short items.

- **Path through the code** — observable behavior → entry point → handler → test. Separate observed links from inferred ones.
- **First verification** — working directory, exact native command if known, expected result, negative case and what this check cannot prove.
- **Smallest blocker** — name the missing prerequisite, its impact and an available fallback. Request access only when the next task requires it.

For example, if a list omits a new field and API access is unknown, find the mapping test. Propose checking both a populated value and a missing value. A passing mapping test leaves the deployed response and browser rendering unverified.

## 4. Adapt after a task is authorized

Keep this phase separate from onboarding. Confirm the environment, role and scope before live work. On HTTP 401 or 403, record the boundary, skip that resource and continue with permitted evidence. Distinguish denied access, failed requests and empty results.

1. Capture the baseline and reproduce the issue with the smallest existing test. Use [data-flow discovery](discover-data-flow.md) if the owning layer is unclear.
2. Make the scoped change, rerun the focused check and cover a negative case. Run the target's relevant regressions. Record results and untested consumers using the [change template](../TEMPLATES/change.md).
3. Save the verified command, prerequisites, expected result and limitations in the team's approved workspace when permitted. If a step keeps recurring, extend an existing fixture or harness first. Keep company-specific adaptations out of My-Toolbox.

On the next task, reuse the verified procedure and recheck only the assumptions that may have changed.
