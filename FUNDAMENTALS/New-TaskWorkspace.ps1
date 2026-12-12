#requires -Version 7.2
# 7.2 or later: the Git guard follows directory links with .NET 6 link APIs.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$WorkItemId,

    # Parent of ADO-<WorkItemId>. Must sit outside every Git checkout.
    [ValidateNotNullOrEmpty()]
    [string]$Root = (Join-Path $HOME 'work-tasks'),

    # Wins over the title read by -FromAzCli.
    [string]$Title,

    # Seed type, state and title with one read-only az call. Never installs the extension.
    [switch]$FromAzCli,

    # Optional explicit organization for -FromAzCli when no az default is configured.
    [ValidatePattern('^https://[A-Za-z0-9.-]+(:\d+)?(/[A-Za-z0-9._~-]+)*/?$')]
    [string]$Organization,

    [ValidateRange(1, 300)]
    [int]$TimeoutSeconds = 60,

    # Opt in to raw az stderr for interactive troubleshooting. It may contain private data.
    [switch]$IncludeCliError,

    # Replace an existing notes.md and summary.md. Evidence folders are never cleared.
    [switch]$Force
)
$ErrorActionPreference = 'Stop'

function Find-GitCheckout([string]$Start) {
    # Check every ancestor for a .git file or directory. Follow directory links so a
    # junction or symlink into a checkout cannot hide it. Fail closed on an unreadable link.
    $pending = [Collections.Generic.Stack[string]]::new()
    $seen = [Collections.Generic.HashSet[string]]::new()
    $pending.Push($Start)
    while ($pending.Count) {
        for ($dir = [IO.DirectoryInfo]$pending.Pop(); $dir -and $seen.Add($dir.FullName); $dir = $dir.Parent) {
            $marker = Join-Path $dir.FullName '.git'
            if ([IO.File]::Exists($marker) -or [IO.Directory]::Exists($marker)) { return $dir.FullName }
            if ($dir.Exists -and $dir.LinkTarget) {
                try { $target = $dir.ResolveLinkTarget($true) } catch {
                    throw "Blocked: cannot resolve the link at '$($dir.FullName)', so the Git checkout guard cannot clear it."
                }
                if ($target) { $pending.Push($target.FullName) }
            }
        }
    }
}

function Get-AdoWorkItemMetadata {
    $az = Get-Command az -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$az) {
        throw 'Azure CLI (az) is not on PATH. Get it through an approved channel, or omit -FromAzCli and pass -Title. Nothing was installed or created.'
    }
    $manual = "az boards work-item show --id $WorkItemId --output json --only-show-errors"
    $start = [Diagnostics.ProcessStartInfo]::new($az.Source)
    foreach ($argument in 'boards', 'work-item', 'show', '--id', "$WorkItemId", '--output', 'json', '--only-show-errors') {
        $start.ArgumentList.Add($argument)
    }
    if ($Organization) { foreach ($argument in '--organization', $Organization) { $start.ArgumentList.Add($argument) } }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.Encoding]::UTF8
    $start.StandardErrorEncoding = [Text.Encoding]::UTF8
    $start.Environment['PYTHONIOENCODING'] = 'utf-8'
    $start.Environment['AZURE_EXTENSION_USE_DYNAMIC_INSTALL'] = 'no'   # never install an extension implicitly
    $process = [Diagnostics.Process]::Start($start)
    try {
        $process.StandardInput.Close()                                   # never answer a prompt
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        # Bound the exit and the pipe drain: a background child that keeps the pipes open must not hang this call.
        $finished = $process.WaitForExit($TimeoutSeconds * 1000) -and
            [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]($stdout, $stderr), 5000)
        if (!$finished) {
            try { $process.Kill($true) } catch { }
            throw "Timed out after $TimeoutSeconds s waiting for '$manual'. Nothing was created and nothing was retried."
        }
        $code = $process.ExitCode
        $json = $stdout.GetAwaiter().GetResult()
        $errorText = $stderr.GetAwaiter().GetResult()
    } finally { $process.Dispose() }

    # CLI output is classified, never echoed: it can carry private URLs or identity details.
    if ($code -ne 0) {
        $cause = switch -Regex ($errorText) {
            'az login|az devops login|AADSTS|authenticat|credential' {
                'Azure CLI is not authenticated for Azure DevOps. Sign in with the employer-approved interactive method, then run this once more.'
                break
            }
            'extension|not recognized|misspelled|is not in the' {
                'The azure-devops extension is unavailable and this script never installs it. Get it through an approved channel.'
                break
            }
            '--org|organization' {
                'No Azure DevOps organization was resolved. Pass -Organization or review az devops configure --list.'
                break
            }
            default { 'The work item may not exist or your identity may not be allowed to read it. Stop on denied access.' }
        }
        $detail = if ($IncludeCliError) { "CLI error: $($errorText.Trim())" }
            else { "CLI output is withheld. Run '$manual' yourself to read it." }
        throw "az boards work-item show failed (exit $code). Likely cause: $cause $detail Nothing was created."
    }
    try { $item = $json | ConvertFrom-Json -ErrorAction Stop } catch { $item = $null }
    if ($null -eq $item -or "$($item.id)" -ne "$WorkItemId" -or $null -eq $item.fields) {
        throw "az exited 0 without returning work item $WorkItemId as JSON. CLI output is withheld. Run '$manual' yourself to read it. Nothing was created."
    }
    # Only these four values leave this function.
    [pscustomobject]@{
        Type  = $item.fields.'System.WorkItemType'
        State = $item.fields.'System.State'
        Title = $item.fields.'System.Title'
    }
}

function ConvertTo-MarkdownCell([string]$Text) {
    # One line that is safe in a heading and in a table cell.
    ($Text -replace '[\p{Cc}\s]+', ' ').Trim() -replace '\|', '\|'
}

$provider = $null
$drive = $null
$rootPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root, [ref]$provider, [ref]$drive)
if ($provider.Name -ne 'FileSystem') { throw "-Root must be a file system path, not a $($provider.Name) path." }
$taskRoot = Join-Path ([IO.Path]::GetFullPath($rootPath)) "ADO-$WorkItemId"

$checkout = Find-GitCheckout $taskRoot
if ($checkout) {
    throw "Blocked: '$taskRoot' is inside the Git checkout at '$checkout'. Task workspaces hold workplace diagnostics and must live outside every repository tree. Choose a -Root outside Git. Nothing was created."
}

$templates = @{
    NotesPath   = Join-Path $PSScriptRoot '../TEMPLATES/task-notes.md'
    SummaryPath = Join-Path $PSScriptRoot '../TEMPLATES/change.md'
}
foreach ($template in $templates.Values) {
    if (!(Test-Path -LiteralPath $template -PathType Leaf)) {
        throw "Missing template '$template'. Check out TEMPLATES next to FUNDAMENTALS."
    }
}
$paths = [ordered]@{
    TaskRoot    = $taskRoot
    NotesPath   = Join-Path $taskRoot 'notes.md'
    SummaryPath = Join-Path $taskRoot 'summary.md'
    BeforeDir   = Join-Path $taskRoot 'before'
    AfterDir    = Join-Path $taskRoot 'after'
    EvidenceDir = Join-Path $taskRoot 'evidence'
}
$toWrite = @('NotesPath', 'SummaryPath' | Where-Object { $Force -or !(Test-Path -LiteralPath $paths[$_]) })

# Unknown values keep their <placeholder> so a person or the next session fills them.
$values = @{ WorkItemId = "$WorkItemId"; CreatedUtc = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ') }
if ($FromAzCli -and $toWrite.Count) {
    # Skipped when both files are kept: a discarded read is still a network call.
    $item = Get-AdoWorkItemMetadata
    if ($item.Type) { $values.WorkItemType = ConvertTo-MarkdownCell $item.Type }
    if ($item.State) { $values.State = ConvertTo-MarkdownCell $item.State }
    if (!$Title) { $Title = $item.Title }
}
if ($Title -and $Title.Trim()) { $values.Title = ConvertTo-MarkdownCell $Title }

foreach ($key in 'TaskRoot', 'BeforeDir', 'AfterDir', 'EvidenceDir') { $null = [IO.Directory]::CreateDirectory($paths[$key]) }
$ignore = Join-Path $taskRoot '.gitignore'
if (!(Test-Path -LiteralPath $ignore)) {
    # Safety net: if this folder is ever moved into a checkout, Git ignores all of it.
    [IO.File]::WriteAllText($ignore, "# Local task workspace. Git must ignore everything here.`n*`n")
}
foreach ($key in $toWrite) {
    # Single pass, so a title that contains a token is never expanded again.
    $text = (Get-Content -LiteralPath $templates[$key] -Raw) -creplace '<(WorkItemId|Title|WorkItemType|State|CreatedUtc)>', {
        $name = $_.Groups[1].Value
        if ($values.ContainsKey($name)) { $values[$name] } else { $_.Value }
    }
    [IO.File]::WriteAllText($paths[$key], $text, [Text.UTF8Encoding]::new($false))
}

[pscustomobject][ordered]@{
    WorkItemId     = $WorkItemId
    TaskRoot       = $paths.TaskRoot
    NotesPath      = $paths.NotesPath
    SummaryPath    = $paths.SummaryPath
    BeforeDir      = $paths.BeforeDir
    AfterDir       = $paths.AfterDir
    EvidenceDir    = $paths.EvidenceDir
    NotesWritten   = 'NotesPath' -in $toWrite
    SummaryWritten = 'SummaryPath' -in $toWrite
}
