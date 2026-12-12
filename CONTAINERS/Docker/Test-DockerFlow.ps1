#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$composeFile = Join-Path $root 'compose.yaml'
$outputDir = Join-Path $root 'output'
$discoveryPath = Join-Path $outputDir 'discovery.json'
$reportPath = Join-Path $outputDir 'docker-flow-summary.json'
$project = "automation-tools-flow-$PID"
$baseUrl = 'http://127.0.0.1:43181'
$started = [datetimeoffset]::UtcNow
$tempLogs = New-TemporaryFile
$up = $false

function Invoke-FlowCompose {
    & docker compose --project-name $project --file $composeFile @args
    if ($LASTEXITCODE) { throw "docker compose $($args -join ' ') failed with exit $LASTEXITCODE." }
}

function Test-PortBusy([int]$Port) {
    $Port -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
}

try {
    & docker info --format '{{.ServerVersion}}' | Out-Null
    if ($LASTEXITCODE) { throw 'Docker daemon is unavailable.' }
    if (Test-PortBusy 43181) { throw 'Host port 43181 is already in use.' }
    if (Test-PortBusy 43182) { throw 'Host port 43182 must be free to prove data-api is not published.' }

    $configText = & docker compose --project-name $project --file $composeFile config --format json
    if ($LASTEXITCODE) { throw 'docker compose config failed.' }
    $config = $configText | ConvertFrom-Json -Depth 100
    $published = @($config.services.PSObject.Properties | Where-Object { $_.Value.ports.Count })
    if ($published.Count -ne 1 -or $published[0].Name -ne 'web-edge' -or
        $published[0].Value.ports[0].host_ip -ne '127.0.0.1') {
        throw 'Only web-edge may publish a loopback host port.'
    }
    Write-Host 'PASS compose config: only web-edge publishes to 127.0.0.1'

    Invoke-FlowCompose up -d --wait --wait-timeout 90
    $up = $true
    $ps = (& docker compose --project-name $project --file $composeFile ps --format json) | ConvertFrom-Json -Depth 20
    if ($LASTEXITCODE -or @($ps).Count -ne 4 -or @($ps | Where-Object { $_.State -ne 'running' -or $_.Health -ne 'healthy' }).Count) {
        throw 'Expected four running, healthy services.'
    }
    Write-Host 'PASS four services running and healthy'

    $dataContainer = & docker compose --project-name $project --file $composeFile ps -q data-api
    $dataInspect = & docker inspect $dataContainer | ConvertFrom-Json -Depth 100
    $dataBinding = $dataInspect[0].NetworkSettings.Ports.'43182/tcp'
    if ($null -ne $dataBinding) { throw 'data-api unexpectedly has a host port binding.' }
    try {
        $unexpected = Invoke-WebRequest 'http://127.0.0.1:43182/health' -NoProxy -TimeoutSec 2
        throw "data-api container port was reachable from host (HTTP $($unexpected.StatusCode))."
    } catch {
        if ($_.Exception.Message -like 'data-api container port was reachable*') { throw }
    }
    Write-Host 'PASS data-api has no binding and its container port is unreachable from host'

    $playwrightCli = Join-Path (Split-Path $root -Parent | Split-Path -Parent) 'UI/Playwright/discover.mjs'
    if (!(Test-Path -LiteralPath $playwrightCli)) { throw 'UI/Playwright/discover.mjs is required for browser discovery.' }
    node $playwrightCli --url "$baseUrl/orders/order-7" --browser msedge --wait-ms 500 --output $discoveryPath
    if ($LASTEXITCODE) { throw 'Read-only Playwright discovery failed.' }
    $discovery = Get-Content -LiteralPath $discoveryPath -Raw | ConvertFrom-Json -Depth 100
    $observation = @($discovery.requests | Where-Object path -eq '/api/app/orders/order-7') | Select-Object -First 1
    if (!$observation -or $observation.status -ne 200 -or
        $observation.responseSchema.displayName -ne 'string' -or
        $observation.responseSchema.id -ne 'string' -or
        $observation.responseSchema.status -ne 'string' -or
        $observation.responseSchema.PSObject.Properties.Name -contains 'raw_cost' -or
        $observation.traceId -notmatch '^[a-f0-9]{32}$') {
        throw 'Unexpected browser-visible schema, status, or trace ID.'
    }
    $traceId = $observation.traceId
    Write-Host 'PASS browser sees the mapped App API schema and trace ID, not raw_cost'

    Start-Sleep -Milliseconds 300
    & docker compose --project-name $project --file $composeFile logs --since $started.ToString('o') --no-color --no-log-prefix |
        Set-Content -LiteralPath $tempLogs.FullName
    if ($LASTEXITCODE) { throw 'Could not read Compose logs.' }
    $timeline = @(& (Join-Path (Split-Path $root -Parent | Split-Path -Parent) 'OBSERVABILITY/Request-Logs/Find-Request.ps1') -TraceId $traceId -Path $tempLogs.FullName)
    $services = @($timeline.Service | Sort-Object -Unique)
    if ($timeline.Count -ne 4 -or ($services -join ',') -ne 'app-api,data-api,de-store,web-edge' -or
        @($timeline | Where-Object Status -ne 200).Count) {
        throw 'The successful trace did not correlate across all four services.'
    }
    Write-Host 'PASS trace correlates web-edge -> app-api -> data-api -> de-store'

    $failure = Invoke-WebRequest "$baseUrl/api/app/orders/missing" -NoProxy -SkipHttpErrorCheck
    $failureParent = $failure.Headers.traceparent | Select-Object -First 1
    if ($failure.StatusCode -ne 404 -or $failureParent -notmatch '^[\da-f]{2}-([\da-f]{32})-') {
        throw 'Deliberate missing-record diagnosis did not return a traceable 404.'
    }
    $failureTrace = $Matches[1]
    Start-Sleep -Milliseconds 300
    & docker compose --project-name $project --file $composeFile logs --since $started.ToString('o') --no-color --no-log-prefix |
        Set-Content -LiteralPath $tempLogs.FullName
    $failureTimeline = @(& (Join-Path (Split-Path $root -Parent | Split-Path -Parent) 'OBSERVABILITY/Request-Logs/Find-Request.ps1') -TraceId $failureTrace -Path $tempLogs.FullName)
    if ($failureTimeline.Count -ne 4 -or @($failureTimeline | Where-Object Status -ne 404).Count) {
        throw 'Deliberate 404 was not diagnosable at every hop.'
    }
    Write-Host 'PASS deliberate 404 is visible at all four hops'

    $imageDigest = (& docker image inspect 'node:22.24.0-alpine3.24' --format '{{index .RepoDigests 0}}').Trim()
    $summary = [ordered]@{
        generatedAt = [datetimeoffset]::UtcNow.ToString('o')
        environment = [ordered]@{
            dockerServer = (& docker info --format '{{.ServerVersion}}').Trim()
            compose = (& docker compose version --short).Trim()
            image = 'node:22.24.0-alpine3.24'
            resolvedImage = $imageDigest
        }
        counts = [ordered]@{ total = 6; passed = 6; failed = 0 }
        visible = [ordered]@{
            page = '/orders/order-7'; route = '/api/app/orders/order-7'; status = 200
            traceId = $traceId; responseSchema = $observation.responseSchema
        }
        hiddenHops = @($timeline | ForEach-Object { [ordered]@{ service = $_.Service; status = $_.Status; durationMs = $_.DurationMs } })
        diagnosis = [ordered]@{ route = '/api/app/orders/missing'; status = 404; correlatedHops = $failureTimeline.Count }
        limitations = @('Synthetic loopback fixture only', 'One successful and one deliberate-failure request', 'Image tag is version-pinned but mutable; resolved digest records this run')
    }
    $null = New-Item -ItemType Directory -Path $outputDir -Force
    $summary | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $reportPath
    [pscustomobject]$summary
} catch {
    if ($up) {
        Write-Host 'Compose state at failure:'
        & docker compose --project-name $project --file $composeFile ps --format json
        & docker compose --project-name $project --file $composeFile logs --since $started.ToString('o') --no-color --tail 100
    }
    throw
} finally {
    & docker compose --project-name $project --file $composeFile down -v --remove-orphans
    $downCode = $LASTEXITCODE
    Remove-Item -LiteralPath $tempLogs.FullName -Force -ErrorAction SilentlyContinue
    if ($downCode) { Write-Error "docker compose down failed with exit $downCode." }
}
