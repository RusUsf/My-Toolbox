# <Technology> — <question>

Describe the resource model, ownership, and what a successful observation proves.

## Step 0 — Recon

From the repo root run `pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path .` scoped to the intended project. Inspect entrypoints, target frameworks, dependency manifests, authentication boundaries and configuration providers read-only. Record blockers and unknowns before changes. Never emit credentials or raw configuration.

For an external checkout, run the scanner from the playbook root with `-Path <target-repo>` using an absolute path. Keep the verification steps below. Replace disposable home-lab fixtures with the target project's native test host or approved sandbox. Use its own test commands and CI evidence.

## Seven-step loop

1. **Discover** installed versions, available commands and required access.
2. **Understand** the resource model, ownership and equivalent UI actions.
3. **Interact** with a bounded CLI or API read and interpret its result.
4. **Practice** locally with disposable fixtures.
5. **Verify** positive, negative and regression cases.
6. **Automate** repeated steps with explicit inputs and failure status.
7. **Transfer** replay instructions, prerequisites and evidence to a clean checkout.

## Setup and discovery

List required and optional tools, version checks, approved no-admin options, connection context, permissions and a bounded discovery command. Use synthetic inputs.

| UI action and filters | Native CLI | API, SDK or object equivalent | Expected result and limits |
| --- | --- | --- | --- |
| <action> | <command> | <operation> | <fields, count, ordering> |

## Reproduce

Provide copyable commands, parameter meanings, sample output, interpretation and an independent cross-check. Include time zone, pagination, truncation and side effects. Explain how to distinguish empty, denied, malformed and unavailable results. Show safe recovery and how an agent can consume the output.

## Verification

Use native JSON, TRX or trace ZIP artifacts and process exit codes. Never scrape stdout tables. Distinguish unreachable (no HTTP response), 401 (authentication), 403 (forbidden), successful empty result (check scope and filters), and assertion failure (compare actual with expected). Report missing evidence separately. Retain sanitized summaries only.

Record status per example, date, versions, environment, test command, observed result, unsupported equivalents and authoritative references. Use Draft, Reviewed, Tested locally, or Integration tested. Link automated checks separately.
