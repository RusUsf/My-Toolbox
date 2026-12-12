# One work workspace, one folder per task

## Give Cursor or Grok this prompt

> Follow My-Toolbox/RECIPES/new-workspace-onboarding.md and the target repository's instructions. Inspect the current workspace read-only. Show me where the code, shared knowledge and current task belong. Identify one existing check I can use and any missing access. Stop before changing files, tools or accounts.

## Reuse the folders you already have

Keep employer checkouts where they are. Choose an approved local workspace **outside every Git checkout**. This example uses `$HOME/Work` as the parent.

```text
Work/
├── Repositories/             Employer checkouts
├── References/My-Toolbox/   Read-only reference, if permitted
└── Workspace/
    ├── AGENTS.md            Shared work instructions, if supported
    ├── DISCOVERY/           Repository map and access notes
    ├── RECIPES/             Verified steps worth repeating
    ├── HARNESS/             Reusable checks
    └── TASKS/
        └── ADO-4242/
            ├── notes.md
            ├── summary.md
            ├── before/
            ├── after/
            └── evidence/
```

Start with just the task folder. Add shared files and folders only when a second task needs them. Keep workplace information inside the approved environment.

## Start or resume a task

When authorized, run this from the My-Toolbox root in PowerShell 7.2+. Replace the sample ID and title. No Azure CLI access is needed.

```powershell
$tasks = Join-Path $HOME 'Work/Workspace/TASKS'
$task = ./FUNDAMENTALS/New-TaskWorkspace.ps1 -Root $tasks -WorkItemId 4242 -Title 'Verify order total'
$task.TaskRoot
```

Use the same `-Root` every time. If you already use the script's default `$HOME/work-tasks`, omit `-Root` and keep using that folder. Rerunning without `-Force` preserves existing notes and summaries.

Follow the [ADO task workflow](ado-task-workflow.md) for the rest. Read **Session handoff** in `notes.md` first, capture sanitized evidence in the task folder and prepare one reviewed update in `summary.md`. Keep code changes in the employer checkout.
