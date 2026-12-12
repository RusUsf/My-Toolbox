#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$TraceId,
    [string]$Path = (Join-Path $PSScriptRoot 'events.jsonl')
)
$ErrorActionPreference = 'Stop'
$lineNumber = 0
Get-Content -LiteralPath $Path | ForEach-Object {
    $lineNumber++
    try {
        $event = ConvertFrom-Json -InputObject $_
        if ($null -eq $event.at -or $event.traceId -isnot [string] -or
            [string]::IsNullOrWhiteSpace($event.traceId)) { throw 'Missing fields' }
        $start = [datetimeoffset]$event.at
    } catch {
        throw "Invalid event at line $lineNumber. Expected JSON with at and traceId."
    }
    if ($event.traceId -ceq $TraceId) {
        [pscustomobject]@{
            StartUtc = $start.UtcDateTime
            Service = $event.service
            Status = $event.status
            DurationMs = $event.durationMs
        }
    }
} | Sort-Object StartUtc
