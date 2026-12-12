#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$Path = '.',
    [ValidateRange(1,65535)][int[]]$Port = @(),
    [string[]]$Require = @(),
    [switch]$Strict
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$Require = @($Require -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$rows = [Collections.Generic.List[object]]::new()
function Add-Check($Category, $Item, $Detected, $Status = 'OK', $Note = '', [bool]$Needed = $false) {
    $required = $Needed -or $Item -in $Require
    if ($required -and $Status -eq 'WARN') { $Status = 'BLOCKED' }
    $rows.Add([pscustomobject]@{
        Category = $Category; Item = $Item; Detected = $Detected
        Required = $required; Status = $Status; Note = $Note
    })
}
function Add-Presence($Category, $Item, [bool]$Found, $Note = '', $Needed = $false) {
    Add-Check $Category $Item $Found $(if ($Found) {'OK'} else {'WARN'}) $Note $Needed
}
function Read-ManifestXml($File) {
    $settings = [Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = 'Prohibit'
    $reader = [Xml.XmlReader]::Create($File, $settings)
    try {
        $doc = [xml]::new()
        $doc.XmlResolver = $null
        $doc.Load($reader)
        return $doc
    } finally { $reader.Dispose() }
}

Add-Check Host OS ([Runtime.InteropServices.RuntimeInformation]::OSDescription)
Add-Check Host PowerShell $PSVersionTable.PSVersion.ToString()
Add-Check Host ExecutionPolicy (Get-ExecutionPolicy).ToString()
if ($IsWindows) {
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    Add-Check Host Elevated ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))
} else {
    Add-Check Host Elevated ([Environment]::UserName -eq 'root')
}
foreach ($key in 'HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY','NODE_EXTRA_CA_CERTS','SSL_CERT_FILE',
                 'SSL_CERT_DIR','REQUESTS_CA_BUNDLE','CURL_CA_BUNDLE','GIT_SSL_CAINFO','NPM_CONFIG_CAFILE') {
    $present = [bool]([Environment]::GetEnvironmentVariable($key) -or
                      [Environment]::GetEnvironmentVariable($key.ToLowerInvariant()))
    Add-Check Environment $key $present $(if (!$present -and $key -in $Require) {'BLOCKED'} else {'OK'})
}
$tools = @{}
foreach ($tool in 'git','pwsh','dotnet','node','npm','curl.exe','jq','rg','docker','az','python') {
    $lookup = if ($tool -eq 'curl.exe' -and !$IsWindows) {'curl'} else {$tool}
    $command = Get-Command $lookup -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $tools[$tool] = $command
    Add-Presence Tool $tool ([bool]$command) 'Executable on PATH'
}
foreach ($browser in 'msedge','chrome') {
    $found = [bool](Get-Command $browser -CommandType Application -ErrorAction SilentlyContinue)
    $vendor = if ($browser -eq 'msedge') {'Microsoft/Edge'} else {'Google/Chrome'}
    foreach ($base in $env:ProgramFiles,[Environment]::GetEnvironmentVariable('ProgramFiles(x86)'),$env:LOCALAPPDATA) {
        if ($base -and (Test-Path -LiteralPath "$base/$vendor/Application/$browser.exe" -PathType Leaf)) { $found = $true }
    }
    Add-Presence Browser $browser $found
}
$cache = if ($env:PLAYWRIGHT_BROWSERS_PATH) { $env:PLAYWRIGHT_BROWSERS_PATH }
    elseif ($IsWindows) { "$env:LOCALAPPDATA/ms-playwright" }
    elseif ($IsMacOS) { "$HOME/Library/Caches/ms-playwright" } else { "$HOME/.cache/ms-playwright" }
$cached = Get-ChildItem -LiteralPath $cache -Directory -ErrorAction SilentlyContinue |
    Where-Object Name -Match '^(chromium(_headless_shell)?|firefox|webkit)-\d+' | Select-Object -First 1
Add-Presence Browser 'playwright-cache' ([bool]$cached) 'Cache directory only, launch untested'

# Inspect the active installation without evaluating MSBuild or restoring projects.
$versions = @{}
if ($tools.dotnet) {
    $exe = Get-Item -LiteralPath $tools.dotnet.Source
    if ($exe.LinkType -and $exe.PSObject.Methods['ResolveLinkTarget']) { $exe = $exe.ResolveLinkTarget($true) }
}
foreach ($family in 'sdk','Microsoft.NETCore.App','Microsoft.AspNetCore.App','Microsoft.WindowsDesktop.App') {
    $relative = if ($family -eq 'sdk') { 'sdk' } else { "shared/$family" }
    $versions[$family] = @(
        if ($tools.dotnet) {
            Get-ChildItem -LiteralPath "$($exe.DirectoryName)/$relative" -Directory -ErrorAction SilentlyContinue |
                Where-Object Name -Match '^\d+\.\d+\.\d+(-[\w.-]+)?$' |
                Where-Object { $family -ne 'sdk' -or (Test-Path -LiteralPath "$($_.FullName)/dotnet.dll") } |
                Select-Object -ExpandProperty Name
        }
    )
    Add-Check DotNet $family ($versions[$family] -join ', ') $(if ($versions[$family].Count) {'OK'} else {'WARN'})
}
foreach ($number in $Port) {
    try {
        $busy = $number -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
        Add-Check TCP "port:$number" $(if ($busy) {'busy'} else {'free'}) $(if ($busy) {'BLOCKED'} else {'OK'}) 'Listener snapshot' $true
    } catch { Add-Check TCP "port:$number" unknown WARN 'Listener enumeration unavailable' $true }
}

function Test-Project($File, $Label) {
    $doc = Read-ManifestXml $File
    $web = $doc.Project.Sdk -match 'Microsoft\.NET\.Sdk\.Web' -or
        $doc.SelectSingleNode('//*[@Include="Microsoft.AspNetCore.App" or @Name="Microsoft.NET.Sdk.Web"]')
    $targets = @($doc.SelectNodes('//*[local-name()="TargetFramework" or local-name()="TargetFrameworks"]') |
        ForEach-Object { $_.InnerText -split ';' } | ForEach-Object { $_.Trim() } | Sort-Object -Unique)
    if (!$targets.Count) { Add-Check Project TargetFramework unknown WARN "$Label inherited or missing target" }
    foreach ($tfm in $targets) {
        if ($tfm -notmatch '^net(?:coreapp)?(\d+)\.(\d+)(?:-[\w.]+)?$') {
            Add-Check Project TargetFramework unknown WARN "$Label requires manual target review"
            continue
        }
        $major = [int]$Matches[1]
        $line = "$major.$($Matches[2])"
        $sdk = @($versions.sdk | Where-Object { [int]($_.Split('.')[0]) -ge $major })
        Add-Presence Project "SDK:$tfm" ($sdk.Count -gt 0) "$Label needs SDK major >= $major" $true
        $families = @('Microsoft.NETCore.App')
        if ($web) { $families += 'Microsoft.AspNetCore.App' }
        foreach ($family in $families) {
            $available = @($versions[$family] | Where-Object { $_.StartsWith("$line.") })
            $found = if ($available.Count) { $available -join ', ' } else { 'missing' }
            Add-Check Runtime "$family $line" $found $(if ($available.Count) {'OK'} else {'BLOCKED'}) "$Label targets $tfm" $true
        }
    }
}
function Test-NodeManifest($File, $Label) {
    $package = Get-Content -Raw -LiteralPath $File.FullName | ConvertFrom-Json -AsHashtable
    $dir = $File.DirectoryName
    $locks = @('package-lock.json','npm-shrinkwrap.json','pnpm-lock.yaml','yarn.lock','bun.lock' |
        Where-Object { Test-Path -LiteralPath "$dir/$_" -PathType Leaf })
    Add-Check Node lockfile ($locks -join ', ') $(if ($locks.Count -eq 1) {'OK'} else {'WARN'}) $Label
    $installed = Test-Path -LiteralPath "$dir/node_modules" -PathType Container
    Add-Presence Node node_modules $installed $Label ([bool]($package.dependencies.Count -or $package.devDependencies.Count))
    foreach ($engine in 'node','npm') {
        $range = $package.engines.$engine
        if (!$range -and $engine -eq 'npm') { continue }
        $actual = $toolVersions[$engine]
        $status = if ($actual) {'OK'} else {'BLOCKED'}
        $note = $Label
        if ($range -and $actual) {
            if ($range -match '^(>=|<|=)?(\d+)(?:\.(\d+))?(?:\.(\d+))?$') {
                $min = [version]::new([int]$Matches[2],[int]$Matches[3],[int]$Matches[4])
                $v = [version]$actual
                $ok = switch ($Matches[1]) {
                    '>=' { $v -ge $min }
                    '<'  { $v -lt $min }
                    default { $v.Major -eq $min.Major -and (!$Matches[3] -or $v.Minor -eq $min.Minor) -and (!$Matches[4] -or $v.Build -eq $min.Build) }
                }
                if (!$ok) { $status = 'BLOCKED' }
                $note += " requires $range"
            } else { $status = 'WARN'; $note += ' complex engines range needs review' }
        }
        Add-Check Node "engines.$engine" $actual $status $note ($status -ne 'WARN')
    }
}

function Test-Sources {
    # Discard CLI output completely. Even source names and paths can contain credentials.
    if ($tools.dotnet) {
        $null = & $tools.dotnet.Source nuget list source --format Short 2>$null
        Add-Presence Sources 'nuget-config' ($LASTEXITCODE -eq 0) 'Source enumeration only, connectivity untested'
        $configs = @("$HOME/.nuget/NuGet/NuGet.Config","$env:APPDATA/NuGet/NuGet.Config")
        foreach ($parent in $ancestors) { $configs += "$parent/NuGet.Config" }
        foreach ($config in $configs | Select-Object -Unique) {
            if (!(Test-Path -LiteralPath $config -PathType Leaf)) { continue }
            try {
                $doc = Read-ManifestXml $config
                foreach ($source in $doc.SelectNodes('/configuration/packageSources/add')) {
                    $public = $source.key -eq 'nuget.org' -and $source.value -eq 'https://api.nuget.org/v3/index.json'
                    Add-Check Sources NuGet $(if ($public) {'nuget.org'} else {'custom (redacted)'}) OK 'Configured entry, availability untested'
                }
            } catch { Add-Check Sources NuGet unknown WARN 'Could not read source configuration' }
        }
    }
    if ($tools.npm) {
        $registry = & $tools.npm.Source config get registry --offline --logs-max=0 --no-update-notifier 2>$null
        if (!$LASTEXITCODE -and [uri]::IsWellFormedUriString([string]$registry,'Absolute') -and ([uri]$registry).Scheme -in 'http','https') {
            $hostName = ([uri]$registry).Host
            if ($hostName -ne 'registry.npmjs.org') { $hostName = 'custom (redacted)' }
            Add-Check Sources 'npm-registry' $hostName OK 'Configured only, connectivity untested'
        } else { Add-Check Sources 'npm-registry' unknown WARN 'Registry not resolved' }
    }
}

function Read-Workspace {
    $root = Get-Item -LiteralPath .
    $ancestors = @(for ($dir = $root; $dir; $dir = $dir.Parent) { $dir.FullName })
    if ($tools.git) {
        $longPaths = & $tools.git.Source config --bool --get core.longpaths 2>$null
        Add-Check Git 'core.longpaths' ([bool]($longPaths -eq 'true')) $(if ($IsWindows -and $longPaths -ne 'true') {'WARN'} else {'OK'}) 'False includes unset'
    }
    $toolVersions = @{}
    foreach ($tool in 'node','npm') {
        if (!$tools[$tool]) { continue }
        $argsList = @('--version')
        if ($tool -eq 'npm') { $argsList += '--offline','--logs-max=0','--no-update-notifier' }
        $value = & $tools[$tool].Source @argsList 2>$null
        if (!$LASTEXITCODE -and [string]$value -match '^v?(\d+\.\d+\.\d+)$') {
            $toolVersions[$tool] = $Matches[1]
            Add-Check Version "$tool.version" $Matches[1]
        }
    }
    Test-Sources
    $pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($root)
    $manifests = [Collections.Generic.List[IO.FileInfo]]::new()
    foreach ($ancestor in $ancestors) {
        if (Test-Path -LiteralPath "$ancestor/global.json" -PathType Leaf) {
            if ($ancestor -ne $root.FullName) { $manifests.Add((Get-Item -LiteralPath "$ancestor/global.json")) }
            break
        }
    }
    while ($pending.Count) {
        $folder = $pending.Pop()
        try { $entries = Get-ChildItem -LiteralPath $folder.FullName -Force }
        catch { Add-Check Workspace directory unknown WARN 'Directory unreadable'; continue }
        foreach ($entry in $entries) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($entry.PSIsContainer) {
                if ($entry.Name -notin '.git','obj','bin','node_modules','Secrets','output','.vs','.venv','TestResults') {
                    $pending.Push($entry)
                }
            } elseif ($entry.Name -in 'global.json','package.json' -or $entry.Extension -eq '.csproj') {
                $manifests.Add($entry)
            }
        }
    }
    foreach ($file in $manifests) {
        $label = [IO.Path]::GetRelativePath($root.FullName,$file.FullName)
        try {
            switch ($file.Name) {
                'global.json' {
                    $pin = (Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Json).sdk.version
                    if (!$pin) { Add-Check Project 'global.json' unpinned WARN $label; break }
                    $selected = $null
                    if ($tools.dotnet) {
                        Push-Location -LiteralPath $file.DirectoryName
                        try { $selected = & $tools.dotnet.Source --version 2>$null; if ($LASTEXITCODE) { $selected = $null } }
                        finally { Pop-Location }
                    }
                    $resolved = $selected -and $selected -in $versions.sdk
                    $wanted = if ($pin -match '^\d+\.\d+\.\d+(-[\w.-]+)?$') { $pin } else { 'invalid version' }
                    Add-Check Project 'global.json' $(if ($resolved) {$selected} else {'unresolved'}) $(if ($resolved) {'OK'} else {'BLOCKED'}) "$label SDK selection for $wanted" $true
                }
                'package.json' { Test-NodeManifest $file $label }
                default { Test-Project $file.FullName $label }
            }
        } catch { Add-Check Workspace manifest unknown BLOCKED "Cannot parse $label" $true }
    }
}

if (Test-Path -LiteralPath $Path -PathType Container -ErrorAction SilentlyContinue) {
    Push-Location -LiteralPath $Path
    try { Read-Workspace } finally { Pop-Location }
} else { Add-Check Workspace Path $false BLOCKED 'Directory unavailable' $true }
foreach ($requested in $Require) {
    if (!$rows.Where({ $_.Item -eq $requested }).Count) { Add-Check Workspace $requested $false BLOCKED 'Unknown or unavailable check' $true }
}
$rows
if ($rows.Where({ $_.Status -eq 'BLOCKED' -and ($Strict -or $_.Item -in $Require) }).Count) { exit 1 }
exit 0
