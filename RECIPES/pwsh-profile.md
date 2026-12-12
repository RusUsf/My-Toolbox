# PowerShell 7 work profile

**Manual setup only.** Agents referencing this repository must skip this recipe unless explicitly asked to change the profile. At work, only Cursor and Grok are approved. Use Grok through the existing approved interface. No separate Grok CLI is assumed.

Use PowerShell 7 for Windows (`pwsh`) in a terminal. No extra modules are required. Run this setup block **once in the shell**. It creates only a missing current-user, current-host profile. Back up any existing content before editing.

```powershell
$PROFILE
if (-not (Test-Path $PROFILE)) {
    $null = New-Item -ItemType Directory -Path (Split-Path $PROFILE) -Force -ErrorAction Stop
    $null = New-Item -ItemType File -Path $PROFILE -ErrorAction Stop
}
if (Get-Command code -CommandType Application -ErrorAction SilentlyContinue) { code $PROFILE }
else { notepad.exe $PROFILE }
```

Paste sections 1 and 2 into the file. Skip section 3 by default. Save and open a fresh `pwsh`. Use `editprofile` and `reload` for later edits. If startup fails, open `pwsh -NoProfile` and restore your backup. Follow workplace execution policies.

## 1. Prompt and startup

The branch cue needs Git. Predictions use local history, so keep secrets out of commands. Older bundled PSReadLine versions may lack ListView.

```powershell
function global:prompt {
    $savedExit = $global:LASTEXITCODE
    try {
        Write-Host 'PS ' -ForegroundColor Green -NoNewline
        Write-Host $PWD.Path -ForegroundColor Cyan -NoNewline
        if ($PWD.Provider.Name -eq 'FileSystem' -and (Get-Command git.exe -ErrorAction SilentlyContinue)) {
            $branch = git.exe branch --show-current 2>$null
            if ($branch) { Write-Host " [$branch]" -ForegroundColor Yellow -NoNewline }
        }
        return '> '
    } finally { $global:LASTEXITCODE = $savedExit }
}

if (-not [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected) {
    if (-not $global:ToolboxReloading) { Clear-Host }
    if (Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue) {
        try {
            Set-PSReadLineOption -PredictionSource History -ErrorAction Stop
            Set-PSReadLineOption -PredictionViewStyle ListView -ErrorAction Stop
        } catch { Write-Warning 'History predictions unavailable in this host.' }
        Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
        Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
        Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    }
    Write-Host "Welcome back, $env:USERNAME | PowerShell $($PSVersionTable.PSVersion)"
}
```

## 2. Daily navigation, files and Git

`gl` normally means `Get-Location`. Omit its `Set-Alias` line to keep that binding. `cppath` copies the current directory or a resolved path. `touch` updates a timestamp without truncating content.

```powershell
function global:ll { Get-ChildItem -Force @args }
function global:lt { Get-ChildItem -Force @args | Sort-Object LastWriteTime -Descending }
Set-Alias -Scope Global grep Select-String
Set-Alias -Scope Global which Get-Command
Set-Alias -Scope Global g git
function global:gs { git status -sb @args }
function global:gd { git diff @args }
function global:Get-RecentGitLog { git log --oneline -n 15 @args }
Set-Alias -Scope Global gl Get-RecentGitLog -Force

function global:.. { Set-Location .. }
function global:... { Set-Location ../.. }
function global:.... { Set-Location ../../.. }
function global:mkcd([string]$Path) {
    $dir = New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop
    Set-Location -LiteralPath $dir.FullName
}
function global:touch([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        (Get-Item -LiteralPath $Path -Force).LastWriteTime = Get-Date
    } else { New-Item -ItemType File -Path $Path -ErrorAction Stop }
}
function global:cppath([string]$Path = '.') {
    Set-Clipboard -Value (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path
}
function global:editprofile {
    if (Get-Command code -CommandType Application -ErrorAction SilentlyContinue) { code $PROFILE }
    else { notepad.exe $PROFILE }
}
function global:reload {
    $ErrorActionPreference = 'Stop'
    $global:ToolboxReloading = $true
    try {
        . $PROFILE
        Write-Host 'Profile reloaded.' -ForegroundColor Green
    } finally { Remove-Variable ToolboxReloading -Scope Global }
}
```

## 3. Optional Cursor launchers

Use this block only if Cursor Agent is already approved and installed. It reserves `cursor` for the CLI and `cursoride .` for the editor. If you use only the IDE, skip this block and keep your existing `cursor` command.

Use `cursor --help` in place, `cursor -Tab --help` in the current Windows Terminal window, or `cursor -Window --help` in a new one. The last two require `wt.exe` and the same profile in the child shell.
```powershell
function global:Invoke-AgentCli {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][ValidateSet('cursor-agent')][string]$Executable,
        [string[]]$DefaultArguments = @(),
        [Parameter(ValueFromRemainingArguments)][string[]]$CliArguments,
        [switch]$Tab,
        [switch]$Window
    )
    if ($Tab -and $Window) { throw 'Choose either -Tab or -Window.' }
    $argv = @($DefaultArguments) + @($CliArguments | Where-Object { $_ -ne $null -and $_.Length -gt 0 })
    $tool = Get-Command $Executable -CommandType Application,ExternalScript -ErrorAction Stop |
        Select-Object -First 1

    if ($Tab -or $Window) {
        $target = if ($Tab) { '0' } else { 'new' }
        function ConvertTo-ShellLiteral([string]$Value) {
            $escaped = [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($Value)
            # Keep literal quotes and command separators out of Terminal's command line.
            $escaped = $escaped.Replace('"', "' + [char]34 + '").Replace(';', "' + [char]59 + '")
            "('$escaped')"
        }
        $items = foreach ($item in $argv) { ConvertTo-ShellLiteral $item }
        $command = "Invoke-AgentCli -Title $(ConvertTo-ShellLiteral $Title) -Executable $(ConvertTo-ShellLiteral $Executable)"
        if ($items) { $command += " -CliArguments @($($items -join ','))" }
        wt.exe -w $target new-tab --title $Title -d $PWD.Path pwsh.exe -NoLogo -NoExit -Command $command
        return
    }

    $previous = $Host.UI.RawUI.WindowTitle
    try {
        $Host.UI.RawUI.WindowTitle = $Title
        & $tool.Path @argv
    } finally { $Host.UI.RawUI.WindowTitle = $previous }
}

function global:cursor { param([switch]$Tab, [switch]$Window)
    Invoke-AgentCli -Title Cursor -Executable cursor-agent -CliArguments $args @PSBoundParameters
}
function global:cursoride { cursor.cmd @args }
```

Check `gs` inside a checkout, type its first letter and press Up, then run `reload`. Expect the banner and confirmation with the previous screen still visible. Restart the shell to remove deleted definitions.
