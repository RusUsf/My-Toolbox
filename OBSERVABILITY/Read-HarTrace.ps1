#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Path
)
$ErrorActionPreference = 'Stop'

function Add-SchemaPath {
    param($Value, [string]$Prefix, [hashtable]$Schema)
    if ($Value -is [pscustomobject]) {
        foreach ($property in $Value.PSObject.Properties) {
            $child = if ($Prefix) { "$Prefix.$($property.Name)" } else { $property.Name }
            Add-SchemaPath -Value $property.Value -Prefix $child -Schema $Schema
        }
        if (!$Value.PSObject.Properties.Count -and $Prefix) { $Schema[$Prefix] = 'object' }
        return
    }
    if ($Value -is [System.Collections.IList]) {
        $items = @($Value)
        if (!$items.Count) { $Schema[$Prefix] = 'array' } else {
            foreach ($item in $items) { Add-SchemaPath -Value $item -Prefix "$Prefix[]" -Schema $Schema }
        }
        return
    }
    $type = if ($null -eq $Value) { 'null' }
        elseif ($Value -is [bool]) { 'boolean' }
        elseif ($Value -is [string]) { 'string' }
        elseif ($Value -is [byte] -or $Value -is [sbyte] -or $Value -is [int16] -or
            $Value -is [uint16] -or $Value -is [int32] -or $Value -is [uint32] -or
            $Value -is [int64] -or $Value -is [uint64]) { 'integer' }
        elseif ($Value -is [single] -or $Value -is [double] -or $Value -is [decimal]) { 'number' }
        else { 'object' }
    if ($Schema.ContainsKey($Prefix)) {
        $Schema[$Prefix] = ((@($Schema[$Prefix] -split '\|') + $type) | Sort-Object -Unique) -join '|'
    } else { $Schema[$Prefix] = $type }
}

function Get-HeaderValue($Headers, [string]$Name) {
    $match = @($Headers | Where-Object { $_.name -is [string] -and $_.name.Equals($Name, 'OrdinalIgnoreCase') })
    if ($match.Count) { return [string]$match[0].value }
    return $null
}

function Get-TraceId($Entry) {
    $sets = @($Entry.request.headers, $Entry.response.headers)
    foreach ($headers in $sets) {
        $parent = Get-HeaderValue $headers 'traceparent'
        if ($parent -match '^[\da-fA-F]{2}-([\da-fA-F]{32})-[\da-fA-F]{16}-[\da-fA-F]{2}$') {
            return $Matches[1].ToLowerInvariant()
        }
    }
    foreach ($name in 'x-correlation-id','x-request-id') {
        foreach ($headers in $sets) {
            $value = Get-HeaderValue $headers $name
            if ($value -match '^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$') { return $value }
        }
    }
    return $null
}

try {
    $har = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -Depth 100
} catch { throw "Invalid HAR JSON: $($_.Exception.Message)" }
if ($null -eq $har.log -or $null -eq $har.log.entries) { throw 'Invalid HAR: missing log.entries.' }

$pages = @{}
$pageNumber = 0
foreach ($page in @($har.log.pages)) {
    # Never emit a page title or full URL because either can contain user-entered data.
    if ($page.id -is [string]) {
        $pageNumber++
        $pages[$page.id] = "page-$pageNumber"
    }
}

foreach ($entry in @($har.log.entries)) {
    try { $uri = [uri][string]$entry.request.url } catch { throw 'Invalid HAR entry request URL.' }
    if (!$uri.IsAbsoluteUri -or $uri.Scheme -notin 'http','https') { throw 'Invalid HAR entry request URL.' }
    $schema = [ordered]@{}
    $mime = [string]$entry.response.content.mimeType
    $text = [string]$entry.response.content.text
    if ($text -and ($mime -match '(?i)(application|text)/(.+\+)?json' -or $text.TrimStart().StartsWith('{') -or $text.TrimStart().StartsWith('['))) {
        try {
            $payload = ConvertFrom-Json -InputObject $text -Depth 100
            $rawSchema = @{}
            Add-SchemaPath -Value $payload -Prefix '' -Schema $rawSchema
            foreach ($key in @($rawSchema.Keys | Sort-Object)) { $schema[$key] = $rawSchema[$key] }
        } catch {
            # Malformed or encoded content has no schema; raw content is never returned.
        }
    }
    [pscustomobject]@{
        Page = if ($entry.pageref -and $pages.ContainsKey([string]$entry.pageref)) { $pages[[string]$entry.pageref] } else { $null }
        Method = ([string]$entry.request.method).ToUpperInvariant()
        Host = $uri.IdnHost.ToLowerInvariant()
        Path = $uri.AbsolutePath
        Status = [int]$entry.response.status
        DurationMs = [math]::Round([double]$entry.time, 2, [MidpointRounding]::AwayFromZero)
        TraceId = Get-TraceId $entry
        ResponseSchema = [pscustomobject]$schema
    }
}
