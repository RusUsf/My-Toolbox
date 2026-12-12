#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [ValidateSet('demo-42','demo-420', IgnoreCase = $false)][string]$TraceId
)
$ErrorActionPreference = 'Stop'
$origin = [datetimeoffset]'2026-01-01T12:00:00Z'
$expected = @(Get-Content -LiteralPath "$PSScriptRoot/../Request-Logs/events.jsonl" |
    ConvertFrom-Json | Where-Object { !$TraceId -or $_.traceId -ceq $TraceId } |
    ForEach-Object {
        [pscustomobject]@{
            startMs = [string]([datetimeoffset]$_.at - $origin).TotalMilliseconds
            traceId = $_.traceId
            service = $_.service
            status = [string]$_.status
            durationMs = [string]$_.durationMs
        }
    })
# Keep the export intact so an omitted panel filter cannot pass verification.
$actual = @(Import-Csv -LiteralPath $CsvPath)
$fields = 'startMs','traceId','service','status','durationMs'
if ($actual.Count -ne $expected.Count) {
    throw "Panel mismatch. Expected $($expected.Count) rows, received $($actual.Count). Check transformations."
}
if (Compare-Object $fields $actual[0].PSObject.Properties.Name -CaseSensitive) {
    throw 'Panel mismatch. Use the five original field names and comma-separated values.'
}
if (Compare-Object $expected $actual -Property $fields -CaseSensitive) {
    throw 'Panel mismatch. Check IDs, offsets, service, status and duration. Export without formatting.'
}
[pscustomobject]@{
    Scope = $(if ($TraceId) { $TraceId } else { 'all' })
    Rows = $actual.Count
    Errors500 = @($actual | Where-Object status -eq '500').Count
    Match = $true
}
