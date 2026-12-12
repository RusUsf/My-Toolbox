#requires -Version 7.0
[CmdletBinding()]
param([switch]$Single, [guid]$CloudExport)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    if (-not (Test-Path ./node_modules/postman-cli/bin/postman.js)) {
        throw 'Run npm ci in APIs/Postman first.'
    }
    node hospital.mjs | Out-Host
    if ($LASTEXITCODE) { throw 'Start the HospitalLab server and verify its Swagger document.' }
    $mode = if ($Single) { 'single' } else { 'data' }
    $source = 'output'
    if ($CloudExport) {
        $source = "output/cloud/$CloudExport"
        $mode = "cloud-$CloudExport-$mode"
        foreach ($kind in 'collection','environment') {
            if (!(Test-Path "$source/hospital.postman_$kind.json")) {
                throw 'Missing downloaded resource. Run Sync-Hospital.ps1 -Apply first.'
            }
        }
    }
    $folder = "./output/history/$mode"
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $previous = Get-ChildItem $folder -Filter '*.json' | Where-Object Name -NotLike '*.run.json' | Sort-Object Name -Descending | Select-Object -First 1
    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss-fff')
    $file = "$folder/$stamp"
    $options = @('collection','run',"$source/hospital.postman_collection.json",'--no-report-events','--bail')
    if (!$Single) { $options += @('-e',"$source/hospital.postman_environment.json",'-d','doctors.json') }
    $options += @('-r','json','--reporter-json-export',"$file.run.json")
    node ./node_modules/postman-cli/bin/postman.js @options | Out-Host
    $code = $LASTEXITCODE
    if (!(Test-Path "$file.run.json")) { throw "No Postman JSON report. CLI exit $code." }
    $summary = (Get-Content "$file.run.json" -Raw | ConvertFrom-Json -Depth 100).run.summary
    if (!$summary.tests -or !$summary.executedRequests) { throw 'Postman report missing required counters.' }
    $result = [ordered]@{
        utc = $stamp; mode = $mode; exitCode = $code
        iterations = $summary.iterations.executed; iterationsFailed = $summary.iterations.errors
        requests = $summary.executedRequests.executed; requestsFailed = $summary.executedRequests.errors
        assertions = $summary.tests.executed; assertionsFailed = $summary.tests.failed
    }
    $result.swaggerHash = (Get-FileHash output/hospital.openapi.json).Hash
    $result.collectionHash = (Get-FileHash "$source/hospital.postman_collection.json").Hash
    if ($previous) {
        $old = Get-Content $previous.FullName -Raw | ConvertFrom-Json
        $result.previous = $old.utc
        $result.contractChanged = $old.swaggerHash -ne $result.swaggerHash
        $result.assertionDelta = $result.assertions - $old.assertions
    }
    $result | ConvertTo-Json | Set-Content "$file.json"
    [pscustomobject]$result
    $count = if ($Single) { 1 } else { 2 }
    if ($code -or $result.iterations -ne $count -or $result.requests -ne 14*$count -or
        $summary.tests.passed -ne 26*$count -or $result.iterationsFailed -or $result.assertionsFailed -or $result.requestsFailed) {
        throw "Incomplete or failed run. Review $file.run.json"
    }
} finally { Pop-Location }
