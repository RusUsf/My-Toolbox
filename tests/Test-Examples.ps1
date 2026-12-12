#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'Suite')]
param(
    # Suites to run. Core is fast and offline. Absent labs report SKIP.
    [Parameter(ParameterSetName = 'Suite')]
    [ValidateSet('Core', 'Playwright', 'Docker', 'Gateway', 'Postman', 'HospitalLab')]
    [string[]]$Suite = 'Core',
    # Every suite, in the order above.
    [Parameter(ParameterSetName = 'All')]
    [switch]$All
)
$ErrorActionPreference = 'Stop'
$suites = [ordered]@{}

$suites.Core = {
    $jwtReader = './FUNDAMENTALS/Read-Jwt.ps1'
    function ConvertTo-TestBase64Url([string]$Text) {
        [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text)).TrimEnd('=').Replace('+','-').Replace('/','_')
    }
    $jwtHeader = ConvertTo-TestBase64Url '{"alg":"RS256","kid":"fixture-key","typ":"JWT"}'
    $validPayload = ConvertTo-TestBase64Url '{"iss":"https://issuer.invalid","aud":"orders-api","sub":"redaction-canary","scp":"orders.read profile","roles":["reader"],"iat":1767225540,"nbf":1767225540,"exp":1767229200}'
    $expiredPayload = ConvertTo-TestBase64Url '{"iss":"https://issuer.invalid","aud":"orders-api","sub":"redaction-canary","exp":1767225599}'
    $validJwt = "$jwtHeader.$validPayload.synthetic-signature-canary"
    $expiredJwt = "$jwtHeader.$expiredPayload.synthetic-signature-canary"
    $now = [datetimeoffset]'2026-01-01T00:00:00Z'
    $decoded = & $jwtReader -Token $validJwt -Now $now
    $expired = & $jwtReader -Token $expiredJwt -Now $now
    $serialized = $decoded | ConvertTo-Json -Compress
    if ($decoded.Alg -ne 'RS256' -or $decoded.Kid -ne 'fixture-key' -or $decoded.Aud -ne 'orders-api' -or
        $decoded.Sub -ne '[REDACTED]' -or $decoded.IsExpired -ne $false -or $expired.IsExpired -ne $true -or
        $decoded.ExpUtc -ne '2026-01-01T01:00:00.0000000Z' -or
        $serialized -match 'redaction-canary|synthetic-signature-canary' -or $serialized -match [regex]::Escape($validJwt)) {
        throw 'Unexpected offline JWT inspection or redaction'
    }
    try {
        $null = & $jwtReader -Token 'not.a.jwt.with.extra.parts' -Now $now
        throw 'Accepted malformed JWT'
    } catch {
        if ($_.Exception.Message -notlike 'Malformed JWT:*') { throw }
    }
    $null = & pwsh -NoProfile -File $jwtReader -Token 'not-a-jwt' -Now '2026-01-01T00:00:00Z' 2>$null
    if ($LASTEXITCODE -eq 0) { throw 'Malformed JWT process should exit nonzero' }
    'PASS JWT valid, expired, malformed, redacted output and nonzero exit (5 checks)'

    $harReader = './OBSERVABILITY/Read-HarTrace.ps1'
    $harFixture = New-TemporaryFile
    try {
        @'
{
  "log": {
    "version": "1.2",
    "creator": { "name": "synthetic-fixture", "version": "1" },
    "pages": [{ "id": "page_1", "title": "Customer canary@corp.invalid" }],
    "entries": [{
      "pageref": "page_1", "time": 12.345,
      "request": {
        "method": "GET",
        "url": "https://gateway.invalid/api/orders/order-7?access_token=secret-canary&email=canary%40corp.invalid",
        "headers": [
          { "name": "Authorization", "value": "Bearer secret-canary" },
          { "name": "Cookie", "value": "sid=secret-canary" },
          { "name": "traceparent", "value": "00-0123456789abcdef0123456789abcdef-0123456789abcdef-01" }
        ],
        "postData": { "mimeType": "application/json", "text": "{\"password\":\"secret-canary\"}" }
      },
      "response": {
        "status": 200,
        "headers": [{ "name": "Set-Cookie", "value": "sid=secret-canary" }],
        "content": {
          "mimeType": "application/json",
          "text": "{\"order\":{\"displayName\":null,\"email\":\"canary@corp.invalid\"},\"items\":[{\"quantity\":2}]}"
        }
      }
    }]
  }
}
'@ | Set-Content -LiteralPath $harFixture.FullName
        $observations = @(& $harReader -Path $harFixture.FullName)
        $harJson = $observations | ConvertTo-Json -Depth 20 -Compress
        if ($observations.Count -ne 1 -or $observations[0].Page -ne 'page-1' -or
            $observations[0].Method -ne 'GET' -or $observations[0].Host -ne 'gateway.invalid' -or
            $observations[0].Path -ne '/api/orders/order-7' -or $observations[0].Status -ne 200 -or
            $observations[0].DurationMs -ne 12.35 -or
            $observations[0].TraceId -ne '0123456789abcdef0123456789abcdef' -or
            $observations[0].ResponseSchema.'order.displayName' -ne 'null' -or
            $observations[0].ResponseSchema.'order.email' -ne 'string' -or
            $observations[0].ResponseSchema.'items[].quantity' -ne 'integer' -or
            $harJson -match 'secret-canary|canary@corp\.invalid|access_token|Authorization|Cookie|Set-Cookie') {
            throw 'Unexpected HAR metadata, schema, trace extraction, or redaction'
        }
    } finally { Remove-Item -LiteralPath $harFixture.FullName }
    'PASS HAR route, trace, schema-only output and credential/PII redaction (10 checks)'

    $guide = Get-Content ./FUNDAMENTALS/README.md -Raw
    $blocks = [regex]::Matches($guide, '(?s)```powershell\s+(.*?)```')
    # Select only the two literal JSON fixtures. Never run prompt, preflight, or HTTP examples.
    $comparisonBlock = @($blocks | Where-Object { $_.Groups[1].Value -match '\$before\s*=' })
    $checksBlock = @($blocks | Where-Object { $_.Groups[1].Value -match '\$before\.id\s+-ceq' })
    if ($comparisonBlock.Count -ne 1 -or $checksBlock.Count -ne 1) { throw 'Missing unique JSON fixture blocks' }
    $comparison = . ([scriptblock]::Create($comparisonBlock[0].Groups[1].Value))
    $checks = @(. ([scriptblock]::Create($checksBlock[0].Groups[1].Value)))
    if (@($comparison).Count -ne 1 -or $comparison.InputObject -cne 'displayName' -or
        $comparison.SideIndicator -ne '=>' -or $checks.Count -ne 4 -or $checks -contains $false) {
        throw 'Unexpected JSON comparison'
    }
    $find = './OBSERVABILITY/Request-Logs/Find-Request.ps1'
    $rows = @(& $find -TraceId demo-42)
    if ($rows.Count -ne 2 -or ($rows.Service -join ',') -ne 'gateway,api' -or
        ($rows.DurationMs -join ',') -ne '125,110' -or ($rows.Status -join ',') -ne '200,200') {
        throw 'Unexpected request timeline'
    }
    if (@(& $find -TraceId unknown).Count -ne 0) { throw 'Expected empty result' }
    if ((& $find -TraceId demo-420).Status -ne 500) { throw 'Missing neighboring error' }
    $temp = New-TemporaryFile
    try {
        'broken' | Set-Content -LiteralPath $temp.FullName
        try {
            & $find -TraceId demo-42 -Path $temp.FullName
            throw 'Accepted malformed input'
        } catch {
            if ($_.Exception.Message -notlike 'Invalid event at line 1.*') { throw }
        }
    } finally { Remove-Item -LiteralPath $temp.FullName }
    'PASS JSON comparison, request timeline, exact filtering, empty result and malformed input'
    $panel = './OBSERVABILITY/Grafana/Test-Panel.ps1'
    $csv = './OBSERVABILITY/Grafana/events.csv'
    $allRows = & $panel -CsvPath $csv
    if ($allRows.Rows -ne 3) { throw 'Expected three TestData input rows' }
    $export = New-TemporaryFile
    try {
        $rows = Import-Csv $csv
        $rows | Where-Object traceId -ceq demo-42 | Export-Csv $export
        if ((& $panel -CsvPath $export -TraceId demo-42).Rows -ne 2) { throw 'Expected two panel rows' }
        $rows | Where-Object traceId -ceq demo-420 | Export-Csv $export
        $null = & $panel -CsvPath $export -TraceId demo-420
        $rows[0].durationMs = '124'
        $rows | Where-Object traceId -ceq demo-42 | Export-Csv $export
        foreach ($bad in @($csv, $export.FullName)) {
            try {
                $null = & $panel -CsvPath $bad -TraceId demo-42
                throw 'Accepted a mismatched panel export'
            } catch {
                if ($_.Exception.Message -notlike 'Panel mismatch*') { throw }
            }
        }
    } finally { Remove-Item -LiteralPath $export.FullName }
    'PASS Grafana offline TestData input, two trace exports, missing filter and changed duration'
    $grafana = './OBSERVABILITY/Grafana/Test-Grafana.ps1'
    $report = & $grafana
    if ($report.Mode -ne 'Offline' -or $report.SourceRows -ne 3 -or
        $report.SelectedRows -ne 2 -or $report.Selected500 -ne 0) {
        throw 'Grafana dashboard did not reproduce the expected selection'
    }
    $frame = New-TemporaryFile
    try {
        foreach ($case in @(
            @{Body='{"results":{"A":{"status":403,"error":"private-canary"}}}'; Expected='Grafana query A failed or is missing'}
            @{Body='{"results":{"A":{"status":200,"frames":[]}}}'; Expected='No frames for query A'}
            @{Body='{"results":{"A":{"frames":[{}]}}}'; Expected='Unexpected Grafana frame schema'}
        )) {
            Set-Content -LiteralPath $frame -Value $case.Body
            try {
                $null = & $grafana -FramePath $frame
                throw 'Accepted a failed, empty or malformed query'
            } catch {
                if ($_.Exception.Message -ne $case.Expected) { throw }
            }
        }
    } finally { Remove-Item -LiteralPath $frame.FullName }
    'PASS Grafana offline dashboard, transformation, denied, empty and malformed frames'

    function fake-gcx {
        $global:LASTEXITCODE = 0
        $command = $args -join ' '
        $dashboard = Get-Content ./OBSERVABILITY/Grafana/lab/requests.json -Raw | ConvertFrom-Json
        if ($command -match ' dashboards get ') {
            [ordered]@{
                apiVersion = 'dashboard.grafana.app/v2'
                spec = [ordered]@{
                    elements = [ordered]@{ 'panel-1' = [ordered]@{ spec = [ordered]@{ data = [ordered]@{
                        spec = [ordered]@{ queries = @([ordered]@{ spec = [ordered]@{ query = [ordered]@{
                            datasource = [ordered]@{ name = 'lab-events' }
                        } } }) }
                    } } } }
                    timeSettings = $dashboard.time
                }
            } | ConvertTo-Json -Depth 20 -Compress
        } elseif ($command -match ' datasources get ') {
            [ordered]@{ metadata = [ordered]@{ name = 'lab-events' }; spec = [ordered]@{
                type = 'grafana-testdata-datasource'
            } } | ConvertTo-Json -Depth 10 -Compress
        } elseif ($command -match '/api/dashboards/uid/lab-requests') {
            [ordered]@{ dashboard = $dashboard } | ConvertTo-Json -Depth 30 -Compress
        } elseif ($command -match '/api/ds/query') {
            Get-Content ./OBSERVABILITY/Grafana/lab/frame.json -Raw
        } else { throw "Unexpected fake gcx command: $command" }
    }
    $priorGrafanaUrl = $env:GRAFANA_URL
    $priorGcxConfig = $env:GCX_CONFIG
    try {
        $env:GRAFANA_URL = 'https://override-canary.invalid'
        $env:GCX_CONFIG = 'private-config-canary.yaml'
        $localReport = & $grafana -GcxPath fake-gcx
        if ($localReport.Mode -ne 'Local' -or $localReport.SourceRows -ne 3 -or
            $env:GRAFANA_URL -cne 'https://override-canary.invalid' -or
            $env:GCX_CONFIG -cne 'private-config-canary.yaml') {
            throw 'Grafana local check failed or did not restore connection overrides'
        }
    } finally {
        if ($null -eq $priorGrafanaUrl) { Remove-Item Env:GRAFANA_URL -ErrorAction SilentlyContinue }
        else { $env:GRAFANA_URL = $priorGrafanaUrl }
        if ($null -eq $priorGcxConfig) { Remove-Item Env:GCX_CONFIG -ErrorAction SilentlyContinue }
        else { $env:GCX_CONFIG = $priorGcxConfig }
        Remove-Item Function:fake-gcx -ErrorAction SilentlyContinue
    }
    'PASS Grafana child gcx isolation and GRAFANA_URL/GCX_CONFIG restoration'

    $scan = './FUNDAMENTALS/Get-Preflight.ps1'
    $fixture = Join-Path ([IO.Path]::GetTempPath()) ("preflight " + [guid]::NewGuid())
    $null = New-Item -ItemType Directory -Path $fixture
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $prior = $env:HTTPS_PROXY
    try {
        $listener.Start()
        $port = $listener.LocalEndpoint.Port
        $env:HTTPS_PROXY = 'https://redaction-canary.invalid'
        '<Project Sdk="Microsoft.NET.Sdk.Web"><PropertyGroup><TargetFramework>net999.0</TargetFramework></PropertyGroup></Project>' |
            Set-Content -LiteralPath "$fixture/Fake.csproj"
        '{"dependencies":{"fake":"1"},"engines":{"node":">=999"}}' | Set-Content -LiteralPath "$fixture/package.json"
        'registry=https://user:redaction-canary@registry.invalid/private/' | Set-Content -LiteralPath "$fixture/.npmrc"
        '<configuration><packageSources><add key="private" value="https://redaction-canary.invalid" /></packageSources></configuration>' |
            Set-Content -LiteralPath "$fixture/NuGet.Config"
        $items = @(& $scan -Path $fixture -Port $port)
        if ($LASTEXITCODE -ne 0 -or ($items | ConvertTo-Json) -match 'redaction-canary') { throw 'Default exit or redaction failed' }
        if (($items[0].PSObject.Properties.Name -join ',') -ne 'Category,Item,Detected,Required,Status,Note') { throw 'Unexpected preflight fields' }
        if (($items | Where-Object Item -eq HTTPS_PROXY).Detected -isnot [bool]) { throw 'Expected presence flag' }
        foreach ($key in 'Microsoft.NETCore.App 999.0','Microsoft.AspNetCore.App 999.0','node_modules',"port:$port",'engines.node') {
            if (($items | Where-Object Item -eq $key).Status -ne 'BLOCKED') { throw "Expected blocker for $key" }
        }
        $null = & $scan -Path $fixture -Require pwsh
        if ($LASTEXITCODE -ne 0) { throw 'Unrelated blocker failed selected requirement' }
        $null = & $scan -Path $fixture -Require 'Microsoft.AspNetCore.App 999.0'
        if ($LASTEXITCODE -ne 1) { throw 'Explicit runtime requirement should fail' }
        $null = & $scan -Path $fixture -Require missing-tool
        if ($LASTEXITCODE -ne 1) { throw 'Unknown requirement should fail' }
        $null = & $scan -Path $fixture -Strict
        if ($LASTEXITCODE -ne 1) { throw 'Strict should fail' }
    } finally {
        $env:HTTPS_PROXY = $prior
        $listener.Stop()
        foreach ($name in 'Fake.csproj','package.json','.npmrc','NuGet.Config') {
            [IO.File]::Delete((Join-Path $fixture $name))
        }
        [IO.Directory]::Delete($fixture)
    }
    'PASS preflight fields, redaction, busy port, missing runtimes, Node and exit gates'

    $scaffold = './FUNDAMENTALS/New-TaskWorkspace.ps1'
    $taskFixture = Join-Path ([IO.Path]::GetTempPath()) "task workspace $([guid]::NewGuid())"
    $taskRoot = Join-Path $taskFixture 'tasks'
    $fakeAz = Join-Path $taskFixture 'fake az'
    $insideCheckout = "./tests/task-guard-$([guid]::NewGuid())"
    $priorPath = $env:PATH
    try {
        foreach ($dir in 'checkout/.git', 'checkout/nested', 'worktree', 'empty', 'fake az') {
            $null = New-Item -ItemType Directory -Path (Join-Path $taskFixture $dir)
        }
        'gitdir: /synthetic/worktrees/fixture' | Set-Content -LiteralPath (Join-Path $taskFixture worktree .git)
        $null = New-Item -ItemType ($IsWindows ? 'Junction' : 'SymbolicLink') -Path (Join-Path $taskFixture link) `
            -Target (Join-Path $taskFixture checkout nested)

        $task = & $scaffold -WorkItemId 4242 -Root $taskRoot -Title "Synthetic | order`nlabel"
        $notes = Get-Content -LiteralPath $task.NotesPath -Raw
        $summary = Get-Content -LiteralPath $task.SummaryPath -Raw
        $layout = [string[]]@(Get-ChildItem -LiteralPath $task.TaskRoot -Force -Name)
        [Array]::Sort($layout, [StringComparer]::Ordinal)
        if (($task.PSObject.Properties.Name -join ',') -ne
            'WorkItemId,TaskRoot,NotesPath,SummaryPath,BeforeDir,AfterDir,EvidenceDir,NotesWritten,SummaryWritten' -or
            $task.TaskRoot -ne (Join-Path $taskRoot 'ADO-4242') -or !$task.NotesWritten -or !$task.SummaryWritten -or
            ($layout -join ',') -ne '.gitignore,after,before,evidence,notes.md,summary.md') {
            throw 'Unexpected task workspace paths or layout'
        }
        $required = @{
            notes   = 'Synthetic \| order label', 'Ephemeral local scratchpad', '## Work item context', '| ID | 4242 |',
                '| Type | <WorkItemType> |', '## Session handoff', '**Single next verification step**', '## Hypotheses log',
                '`Testing`, `Confirmed` or `Refuted`', '## Diagnostics and stored procedure / query lab',
                '## Candidate touchpoints', 'repo -> path/to/file.ext:Lstart-Lend'
            summary = '# ADO-4242 Synthetic \| order label', '**Evidence rule**', '## Executive summary (ADO-ready)',
                '### Observed facts', '### Inferred / untested risks', '## Code and configuration changes',
                '### 1. `path/to/file.ext:Lstart-Lend`', '**Before**', '**After**', '**Why / verifying check**'
        }
        $absent = @($required.notes | Where-Object { !$notes.Contains($_) }) +
            @($required.summary | Where-Object { !$summary.Contains($_) })
        $stamp = '\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ'
        if ($absent.Count -or $notes -notmatch $stamp -or $summary -notmatch $stamp -or
            "$notes$summary" -match '<(WorkItemId|Title|CreatedUtc)>') {
            throw "Unexpected generated notes or summary. Missing: $($absent -join '; ')"
        }

        # Parse every recipe block. Run only the offline preview. Never run prompt, az, or browser examples.
        $recipeBlocks = [regex]::Matches((Get-Content ./RECIPES/ado-task-workflow.md -Raw), '(?s)```powershell\s+(.*?)```')
        foreach ($block in $recipeBlocks) { $null = [scriptblock]::Create($block.Groups[1].Value) }
        $previewBlock = @($recipeBlocks | Where-Object { $_.Groups[1].Value -match 'Executive summary' })
        if ($previewBlock.Count -ne 1) { throw 'Missing unique executive summary preview block' }
        $preview = & ([scriptblock]::Create($previewBlock[0].Groups[1].Value))
        if ($preview -match '(?m)^#' -or $preview -notmatch ('(?s)^- \*\*Symptom / impact\*\*.*\*\*Verified root cause\*\*' +
            '.*\*\*Change\*\*.*\*\*Proof\*\*.*\*\*Remaining risk & owner\*\*[^\n]*$')) {
            throw 'Recipe preview did not return only the ADO-ready executive summary'
        }

        'baseline' | Set-Content -LiteralPath (Join-Path $task.BeforeDir 'baseline.json')
        Add-Content -LiteralPath $task.NotesPath, $task.SummaryPath -Value 'keep-canary'
        $kept = & $scaffold -WorkItemId 4242 -Root $taskRoot -Title 'Replacement title'
        $keptNotes = Get-Content -LiteralPath $task.NotesPath -Raw
        $keptSummary = Get-Content -LiteralPath $task.SummaryPath -Raw
        if ($kept.NotesWritten -or $kept.SummaryWritten -or "$keptNotes$keptSummary" -match 'Replacement title' -or
            $keptNotes -notmatch 'keep-canary' -or $keptSummary -notmatch 'keep-canary') {
            throw 'Rerun overwrote notes.md or summary.md without -Force'
        }
        $forced = & $scaffold -WorkItemId 4242 -Root $taskRoot -Title 'Replacement title' -Force
        $forcedNotes = Get-Content -LiteralPath $task.NotesPath -Raw
        $forcedSummary = Get-Content -LiteralPath $task.SummaryPath -Raw
        if (!$forced.NotesWritten -or !$forced.SummaryWritten -or "$forcedNotes$forcedSummary" -match 'keep-canary' -or
            $forcedNotes -notmatch 'Replacement title' -or $forcedSummary -notmatch 'Replacement title' -or
            !(Test-Path -LiteralPath (Join-Path $task.BeforeDir 'baseline.json'))) {
            throw '-Force did not replace both files or did not keep captured evidence'
        }

        # .git directory, .git file, a link into a checkout, and this checkout when it is one.
        $guarded = @('checkout/nested/tasks', 'worktree/tasks', 'link/tasks' | ForEach-Object { Join-Path $taskFixture $_ })
        if (Test-Path -LiteralPath ./.git) { $guarded += $insideCheckout }
        foreach ($inside in $guarded) {
            try {
                $null = & $scaffold -WorkItemId 4242 -Root $inside -Title 'Synthetic'
                throw 'Accepted a root inside a Git checkout'
            } catch {
                if ($_.Exception.Message -notlike 'Blocked:*is inside the Git checkout at*Nothing was created.') { throw }
            }
            if (Test-Path -LiteralPath $inside) { throw "Git guard still created $inside" }
        }

        $env:PATH = Join-Path $taskFixture 'empty'
        try {
            $null = & $scaffold -WorkItemId 4243 -Root $taskRoot -FromAzCli
            throw 'Accepted a missing az'
        } catch {
            if ($_.Exception.Message -notlike 'Azure CLI (az) is not on PATH*') { throw }
        }
        if (Test-Path -LiteralPath (Join-Path $taskRoot 'ADO-4243')) { throw 'Missing az still created a workspace' }

        # Synthetic az: records its arguments, fails as unauthenticated for 4244, else returns a payload with canaries.
        [ordered]@{ id = 4243; rev = 7; url = 'https://private-canary.invalid/_apis/wit/workItems/4243'; fields = [ordered]@{
            'System.WorkItemType' = 'Bug'; 'System.State' = 'Active'; 'System.Title' = "Se$([char]0xF1)al | synthetic"
            'System.AssignedTo' = @{ uniqueName = 'canary@corp.invalid' }; 'System.Description' = 'secret-canary' } } |
            ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $fakeAz 'payload.json')
        if ($IsWindows) {
            '@echo off', '>"%~dp0args.txt" echo %*', 'if "%5"=="4244" (', '  >&2 echo AADSTS50076 secret-canary: run az login',
                '  exit /b 1', ')', 'type "%~dp0payload.json"' | Set-Content -LiteralPath (Join-Path $fakeAz 'az.cmd')
        } else {
            '#!/bin/sh', 'dir=$(dirname "$0")', 'printf "%s\n" "$*" > "$dir/args.txt"',
                'if [ "$5" = "4244" ]; then echo "AADSTS50076 secret-canary: run az login" >&2; exit 1; fi',
                'cat "$dir/payload.json"' | Set-Content -LiteralPath (Join-Path $fakeAz 'az')
            chmod +x (Join-Path $fakeAz 'az')
        }
        $env:PATH = "$fakeAz$([IO.Path]::PathSeparator)$priorPath"
        $seeded = & $scaffold -WorkItemId 4243 -Root $taskRoot -FromAzCli
        $seededText = (Get-Content -LiteralPath $seeded.NotesPath -Raw) + (Get-Content -LiteralPath $seeded.SummaryPath -Raw)
        $azArgs = (Get-Content -LiteralPath (Join-Path $fakeAz 'args.txt') -Raw).Trim()
        Remove-Item -LiteralPath (Join-Path $fakeAz 'args.txt')
        $null = & $scaffold -WorkItemId 4243 -Root $taskRoot -FromAzCli
        if ($azArgs -cne 'boards work-item show --id 4243 --output json --only-show-errors' -or
            (Test-Path -LiteralPath (Join-Path $fakeAz 'args.txt')) -or
            !$seededText.Contains('| Type | Bug |') -or !$seededText.Contains('| State when seeded | Active |') -or
            !$seededText.Contains("# ADO-4243 Se$([char]0xF1)al \| synthetic") -or
            "$seededText$($seeded | ConvertTo-Json)" -match 'canary') {
            throw 'Unexpected az seed command, metadata, repeated call or redaction'
        }
        try {
            $null = & $scaffold -WorkItemId 4244 -Root $taskRoot -FromAzCli
            throw 'Accepted a failed az call'
        } catch {
            if ($_.Exception.Message -notlike 'az boards work-item show failed (exit 1)*not authenticated*' -or
                $_.Exception.Message -match 'canary|AADSTS') { throw }
        }
        try {
            $null = & $scaffold -WorkItemId 4244 -Root $taskRoot -FromAzCli -IncludeCliError
            throw 'Accepted a failed az call with -IncludeCliError'
        } catch {
            if ($_.Exception.Message -notmatch 'CLI error:.*AADSTS50076 secret-canary') { throw }
        }
        if (Test-Path -LiteralPath (Join-Path $taskRoot 'ADO-4244')) { throw 'Failed az call still created a workspace' }
    } finally {
        $env:PATH = $priorPath
        $link = Join-Path $taskFixture link
        if (Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link) }
        foreach ($leftover in $taskFixture, $insideCheckout) {
            if (Test-Path -LiteralPath $leftover) { Remove-Item -LiteralPath $leftover -Recurse -Force }
        }
    }
    "PASS task workspace layout, pre-fill, no-overwrite, -Force, recipe preview, Git guard on $($guarded.Count) roots, az seed, redaction and failures"

    # Anti-bloat: AGENTS.md loads on every agent turn and README.md is the router.
    $agentLines = @(Get-Content ./AGENTS.md).Count
    $readmeLines = @(Get-Content ./README.md).Count
    if ($agentLines -gt 35 -or $readmeLines -gt 110) {
        throw "Routing docs over budget: AGENTS.md $agentLines/35 lines, README.md $readmeLines/110 lines"
    }
    "PASS routing budget AGENTS.md $agentLines/35 lines, README.md $readmeLines/110 lines"

    # Resolve local relative Markdown file links without network access.
    $linkDocs = @('./README.md', './AGENTS.md', './ROADMAP.md', './FUNDAMENTALS/README.md') +
        @(Get-ChildItem ./RECIPES -Filter *.md -File | Select-Object -ExpandProperty FullName) +
        @(Get-ChildItem ./TEMPLATES -Filter *.md -File | Select-Object -ExpandProperty FullName) +
        @('./APIs/Gateway/README.md', './OBSERVABILITY/Grafana/README.md', './OBSERVABILITY/Grafana/CLI.md',
            './OBSERVABILITY/Grafana/verification.md' | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    $repoRoot = (Get-Location).Path
    $broken = foreach ($doc in $linkDocs) {
        $content = Get-Content -LiteralPath $doc -Raw
        foreach ($match in [regex]::Matches($content, '(?<!!)\[[^\]]+\]\((?<target><[^>]+>|[^)\s]+)')) {
            $target = $match.Groups['target'].Value.Trim('<>')
            if ($target -match '^(#|[a-z][a-z0-9+.-]*:|//)') { continue }
            $filePart = [Uri]::UnescapeDataString(($target -split '#', 2)[0])
            if (!$filePart) { continue }
            $resolved = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $doc) $filePart))
            if (Test-Path -LiteralPath $resolved) { continue }
            $relative = [IO.Path]::GetRelativePath($repoRoot, $resolved).Replace('\', '/')
            "$doc -> $target"
        }
    }
    if ($broken.Count) { throw "Broken relative Markdown links: $($broken -join '; ')" }
    "PASS relative Markdown links in $($linkDocs.Count) routing, recipe, template and lab documents"

    # Search shield: ./.ignore must keep generated output out of default searches.
    if (Get-Command rg -CommandType Application -ErrorAction SilentlyContinue) {
        $searchable = @(& rg --no-config --files | ForEach-Object { $_.Replace('\', '/') })
        if ($LASTEXITCODE) { throw "rg --files failed (exit $LASTEXITCODE)" }
        $shielded = '(^|/)(node_modules|bin|obj|output|artifacts|test-results|TestResults)/'
        $leaked = @($searchable -match $shielded)
        $missing = @('README.md', 'AGENTS.md', 'tests/Test-Examples.ps1' | Where-Object { $_ -notin $searchable })
        if ($leaked.Count -or $missing.Count -or $searchable.Count -ge 150) {
            throw ("Search shield failed: $($searchable.Count) searchable files (must be under 150), " +
                "$($leaked.Count) generated paths (first: '$($leaked | Select-Object -First 1)'), " +
                "missing core files: '$($missing -join ', ')'. Review ./.ignore")
        }
        "PASS search shield $($searchable.Count) searchable files, 0 generated paths, core files visible"
    } else { 'SKIP search shield, rg unavailable on PATH' }
}

$suites.Playwright = {
    if (Test-Path ./UI/Playwright/package.json) {
        $cli = './UI/Playwright/node_modules/@playwright/test/cli.js'
        if (!(Test-Path $cli)) { throw 'Missing local Playwright dependency. See UI/Playwright/README.md.' }
        if ($env:LAB_DIAGNOSE -eq '1') { throw 'Clear LAB_DIAGNOSE before running the regression suite.' }
        $report = './UI/Playwright/artifacts/normal/report.json'
        $started = [datetime]::UtcNow
        node $cli test --config ./UI/Playwright/playwright.config.mjs
        $code = $LASTEXITCODE
        if (!(Test-Path $report) -or (Get-Item $report).LastWriteTimeUtc -lt $started) {
            throw "No fresh Playwright JSON report. Check the browser, port and configuration (exit $code)."
        }
        $run = Get-Content $report -Raw | ConvertFrom-Json -Depth 100
        $stats = $run.stats
        if ($code -or $run.errors.Count -or $stats.expected -lt 7 -or $stats.unexpected -ne 0 -or
            $stats.skipped -ne 0 -or $stats.flaky -ne 0) {
            throw "Incomplete or failed Playwright suite. Review $report"
        }
        "PASS Playwright $($stats.expected) expected, 0 unexpected, 0 skipped, 0 flaky"
    } else { 'SKIP UI/Playwright absent from checkout' }
}

$suites.Docker = {
    if (!(Test-Path ./CONTAINERS/Docker/Test-DockerFlow.ps1)) {
        'SKIP CONTAINERS/Docker absent from checkout'
    } elseif (!(Get-Command docker -ErrorAction SilentlyContinue)) {
        'SKIP Docker CLI unavailable'
    } else {
        $null = & docker info --format '{{.ServerVersion}}' 2>$null
        if ($LASTEXITCODE) {
            'SKIP Docker daemon stopped or inaccessible'
        } else {
            $dockerReport = './CONTAINERS/Docker/output/docker-flow-summary.json'
            $dockerStarted = [datetime]::UtcNow
            $dockerRun = & ./CONTAINERS/Docker/Test-DockerFlow.ps1
            $dockerCode = $LASTEXITCODE
            if ($dockerCode -or !(Test-Path $dockerReport) -or
                (Get-Item $dockerReport).LastWriteTimeUtc -lt $dockerStarted) {
                throw "No fresh successful Docker flow report (exit $dockerCode)."
            }
            $dockerSummary = Get-Content $dockerReport -Raw | ConvertFrom-Json -Depth 100
            if ($dockerSummary.counts.total -lt 6 -or $dockerSummary.counts.passed -ne $dockerSummary.counts.total -or
                $dockerSummary.counts.failed -ne 0 -or $dockerSummary.hiddenHops.Count -ne 4) {
                throw "Incomplete Docker flow. Review $dockerReport"
            }
            "PASS Docker flow $($dockerSummary.counts.passed)/$($dockerSummary.counts.total), 4 correlated hops, 0 failed"
        }
    }
}

$suites.Gateway = {
    if (Test-Path ./APIs/Gateway/test.mjs) {
        $gatewayArtifact = './APIs/Gateway/output/gateway-test-summary.json'
        $gatewayStarted = [datetime]::UtcNow
        node ./APIs/Gateway/test.mjs
        $gatewayCode = $LASTEXITCODE
        if (!(Test-Path $gatewayArtifact) -or (Get-Item $gatewayArtifact).LastWriteTimeUtc -lt $gatewayStarted) {
            throw "No fresh Gateway JSON summary (exit $gatewayCode)."
        }
        $gatewayRun = Get-Content $gatewayArtifact -Raw | ConvertFrom-Json -Depth 100
        if ($gatewayCode -or $gatewayRun.counts.total -lt 13 -or $gatewayRun.counts.passed -ne $gatewayRun.counts.total -or
            $gatewayRun.counts.failed -ne 0) {
            throw "Incomplete or failed Gateway suite. Review $gatewayArtifact"
        }
        "PASS Gateway $($gatewayRun.counts.passed)/$($gatewayRun.counts.total), 0 failed"
    } else { 'SKIP APIs/Gateway absent from checkout' }
}

$suites.Postman = {
    if (!(Test-Path ./APIs/Postman/test.mjs)) {
        'SKIP APIs/Postman absent from checkout'
        return
    }
    if (!(Test-Path ./APIs/Postman/node_modules/postman-cli/bin/postman.js)) {
        throw 'Missing local Postman dependency. See APIs/Postman/README.md.'
    }
    node ./APIs/Postman/test.mjs
    if ($LASTEXITCODE) { throw 'Local Postman fixtures failed' }
}

$suites.HospitalLab = {
    $project = './APIs/Postman/HospitalLab.Tests/HospitalLab.Tests.csproj'
    $results = './APIs/Postman/HospitalLab.Tests/TestResults'
    if (!(Test-Path $project)) {
        'SKIP HospitalLab absent from checkout'
        return
    }
    if (!(Test-Path ./APIs/Postman/HospitalLab/Controllers)) {
        'SKIP HospitalLab controller sources absent from checkout'
        return
    }
    if (!(Test-Path ./APIs/Postman/node_modules/postman-cli/bin/postman.js)) {
        throw 'Missing local Postman dependency. See APIs/Postman/README.md.'
    }
    if (!(Test-Path ./APIs/Postman/HospitalLab.Tests/obj/project.assets.json)) {
        throw 'Missing restored dependencies. See APIs/Postman/HospitalLab/README.md. Nothing was installed.'
    }
    $trx = "hospital-$([guid]::NewGuid()).trx"
    dotnet test $project -c Release --no-restore --logger "trx;LogFileName=$trx" --results-directory $results
    $code = $LASTEXITCODE
    if (!(Test-Path "$results/$trx")) { throw "Missing TRX. Build or test host failed (exit $code)." }
    $counts = ([xml](Get-Content "$results/$trx" -Raw)).TestRun.ResultSummary.Counters
    if ($code -or [int]$counts.passed -lt 4 -or $counts.passed -ne $counts.total) {
        throw "Review TRX $trx. Passed $($counts.passed) of $($counts.total)."
    }
    "PASS HospitalLab TRX $($counts.passed)/$($counts.total)"

    # Reuse only the disposable host. Never stop a pre-existing listener.
    $owned = $null
    try {
        $busy = 5187 -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
        if (!$busy) {
            $start = [Diagnostics.ProcessStartInfo]::new('dotnet')
            $start.ArgumentList.Add('./APIs/Postman/HospitalLab/bin/Release/net10.0/HospitalLab.dll')
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.Environment['Logging__LogLevel__Default'] = 'Warning'
            $owned = [Diagnostics.Process]::Start($start)
        }
        $identity = $null
        for ($attempt = 0; $attempt -lt 40; $attempt++) {
            if ($owned -and $owned.HasExited) { throw 'HospitalLab exited during startup' }
            try {
                $identity = Invoke-RestMethod 'http://127.0.0.1:5187/lab' -NoProxy -TimeoutSec 2 -MaximumRedirection 0
                break
            } catch {
                if ($_.Exception.Response) { throw "Host check HTTP $([int]$_.Exception.Response.StatusCode)" }
                if ($busy) { break }
                Start-Sleep -Milliseconds 250
            }
        }
        if (!$identity) { throw 'HospitalLab unreachable on 5187' }
        if ($identity.lab -ne 'hospital-sqlite-v1') { throw 'Unexpected listener on 5187' }
        $run = ./APIs/Postman/Test-Hospital.ps1
        "PASS HospitalLab HTTP $($run.requests) requests, $($run.assertions) assertions"
    } finally {
        if ($owned) {
            if (!$owned.HasExited) { $owned.Kill(); $owned.WaitForExit() }
            $owned.Dispose()
        }
    }
}

Push-Location (Split-Path $PSScriptRoot)
try {
    foreach ($name in $suites.Keys) {
        if ($All -or $name -in $Suite) { & $suites[$name] }
    }
} finally { Pop-Location }
