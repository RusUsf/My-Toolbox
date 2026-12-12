#requires -Version 7.0
$ErrorActionPreference = 'Stop'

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
