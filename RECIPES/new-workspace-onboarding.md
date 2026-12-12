# One work workspace, one folder per task

## Give Cursor or Grok this prompt

Open your work repository. Adjust the reference path if needed, then copy this prompt.

```text
I am onboarding into a new engineering environment. Help me set up a simple,
reusable workspace for agent-assisted development.

My reference repository is at ~/Work/References/My-Toolbox. Read these files first:
- README.md
- AGENTS.md
- RECIPES/new-workspace-onboarding.md
- RECIPES/ado-task-workflow.md

Use these recipes as patterns. Follow my employer's policies, the target
repository's instructions and the team's existing conventions.

Start with local, read-only discovery in the current work workspace.
1. Identify the relevant repositories and where the current task belongs.
2. Identify available development tools, runtimes and dependencies.
3. Find existing build, test and debugging procedures.
4. Report which access is verified, unknown or blocked based on local evidence.
5. Suggest where to keep shared knowledge and task folders outside Git.
6. Find existing automation or test harnesses we can reuse.
7. Recommend the smallest useful next step, including one check and its expected result.

Only Cursor and Grok are approved AI tools. Do not install tools, configure
agents, change my profile, write files or contact remote services.
Keep workplace information in the approved work environment. Never write it
into My-Toolbox.

Keep the plan simple. Add tooling only when a real task calls for it.
Report your findings and recommendations in chat, then stop.
```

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
