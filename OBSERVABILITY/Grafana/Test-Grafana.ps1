#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Offline')]
param(
    # Opt in to the disposable loopback lab only. Supply a path to gcx.
    [Parameter(Mandatory,ParameterSetName='Local')][string]$GcxPath,
    [Parameter(ParameterSetName='Offline')][string]$FramePath = "$PSScriptRoot/lab/frame.json"
)
$ErrorActionPreference = 'Stop'
$lab = "$PSScriptRoot/lab"
function Read-LabJson([string[]]$Arguments, [string]$InputJson) {
    $prior = @(Get-ChildItem Env: | Where-Object Name -Match '^(GRAFANA_|GCX_)' |
        ForEach-Object { [pscustomobject]@{ Name = $_.Name; Value = $_.Value } })
    try {
        Get-ChildItem Env: | Where-Object Name -Match '^(GRAFANA_|GCX_)' |
            Remove-Item -ErrorAction Stop
        $env:GCX_TELEMETRY = 'disabled'
        $raw = $InputJson | & $GcxPath --config "$lab/gcx.yaml" --context lab @Arguments -o json 2>$null
        $code = $LASTEXITCODE
    } finally {
        Get-ChildItem Env: | Where-Object Name -Match '^(GRAFANA_|GCX_)' |
            Remove-Item -ErrorAction Stop
        foreach ($item in $prior) { Set-Item -LiteralPath "Env:$($item.Name)" -Value $item.Value }
    }
    if ($code) { throw "gcx $($Arguments[0]) failed (exit $code). Stop and check local access." }
    try { $raw -join "`n" | ConvertFrom-Json -Depth 100 }
    catch { throw 'Invalid gcx JSON output' }
}

$dashboard = Get-Content "$lab/requests.json" -Raw | ConvertFrom-Json
$local = $PSCmdlet.ParameterSetName -eq 'Local'
if ($local) {
    $resource = Read-LabJson @('dashboards','get','lab-requests')
    $query = $resource.spec.elements.'panel-1'.spec.data.spec.queries[0].spec.query
    $window = $resource.spec.timeSettings
    if ($resource.apiVersion -cne 'dashboard.grafana.app/v2' -or
        $query.datasource.name -cne 'lab-events' -or
        [datetimeoffset]$window.from -ne [datetimeoffset]$dashboard.time.from -or
        [datetimeoffset]$window.to -ne [datetimeoffset]$dashboard.time.to) {
        throw 'Unexpected lab dashboard version, source or UTC range'
    }
    $sourceInfo = Read-LabJson @('datasources','get','lab-events')
    if ($sourceInfo.metadata.name -cne 'lab-events' -or
        $sourceInfo.spec.type -cne 'grafana-testdata-datasource') {
        throw 'Unexpected lab data source'
    }
    $dashboard = (Read-LabJson @('api','/api/dashboards/uid/lab-requests')).dashboard
}
$panel = $dashboard.panels[0]
$target = $panel.targets[0]
$transform = $panel.transformations[0]
$filter = $transform.options.filters[0]
if ($dashboard.uid -cne 'lab-requests' -or $panel.id -ne 1 -or $panel.targets.Count -ne 1 -or
    $target.refId -cne 'A' -or $target.datasource.uid -cne 'lab-events' -or
    $target.scenarioId -cne 'csv_content' -or
    $target.csvContent -cne ((Get-Content "$PSScriptRoot/events.csv") -join "`n") -or
    $panel.transformations.Count -ne 1 -or $transform.id -cne 'filterByValue' -or
    $transform.disabled -or $transform.options.type -cne 'include' -or
    $transform.options.filters.Count -ne 1 -or $filter.fieldName -cne 'traceId' -or
    $filter.config.id -cne 'equal' -or $filter.config.options.value -cne 'demo-42') {
    throw 'Unexpected lab dashboard, source or filter'
}
if ($local) {
    # Rebuild only the known TestData read. Never replay arbitrary dashboard queries.
    $body = @{
        from = ([datetimeoffset]$window.from).ToUnixTimeMilliseconds().ToString()
        to = ([datetimeoffset]$window.to).ToUnixTimeMilliseconds().ToString()
        queries = @(@{
            datasource = @{ uid = 'lab-events'; type = 'grafana-testdata-datasource' }
            refId = 'A'
            scenarioId = 'csv_content'
            csvContent = $target.csvContent
        })
    } | ConvertTo-Json -Depth 6 -Compress
    $response = Read-LabJson @('api','/api/ds/query','-d','@-') $body
} else {
    $response = Get-Content -LiteralPath $FramePath -Raw | ConvertFrom-Json
}
$result = $response.results.A
if (!$result -or $result.error -or ($null -ne $result.status -and $result.status -ne 200)) {
    throw 'Grafana query A failed or is missing'
}
if ($result.frames.Count -eq 0) { throw 'No frames for query A' }
$frame = $result.frames[0]
$names = $frame.schema.fields.name
$columns = $frame.data.values
if ($result.frames.Count -ne 1 -or $frame.schema.refId -cne 'A' -or
    ($names -join ',') -cne 'startMs,traceId,service,status,durationMs' -or $columns.Count -ne 5) {
    throw 'Unexpected Grafana frame schema'
}
$count = $columns[0].Count
foreach ($column in $columns) {
    if ($column -isnot [array] -or $column.Count -ne $count) { throw 'Malformed Grafana columns' }
}
if (!$count) { throw 'No rows for query A' }
$rows = for ($i = 0; $i -lt $count; $i++) {
    $row = [ordered]@{}
    for ($j = 0; $j -lt $names.Count; $j++) { $row[$names[$j]] = $columns[$j][$i] }
    [pscustomobject]$row
}
$id = $filter.config.options.value
$temp = New-TemporaryFile
try {
    $rows | Export-Csv -LiteralPath $temp
    $source = & "$PSScriptRoot/Test-Panel.ps1" -CsvPath $temp
    $rows | Where-Object traceId -ceq $id | Export-Csv -LiteralPath $temp
    $selected = & "$PSScriptRoot/Test-Panel.ps1" -CsvPath $temp -TraceId $id
} finally { Remove-Item -LiteralPath $temp.FullName }
[pscustomobject]@{
    Mode = $PSCmdlet.ParameterSetName
    SourceRows = $source.Rows
    Source500 = $source.Errors500
    SelectedRows = $selected.Rows
    Selected500 = $selected.Errors500
}
