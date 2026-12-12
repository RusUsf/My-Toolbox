#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$KeyFile,
    [ValidateRange(1, 20)][int]$Limit = 20,
    [switch]$ShowDetails
)
$ErrorActionPreference = 'Stop'
$key = (Get-Content -Raw -LiteralPath $KeyFile)?.Trim()
if ([string]::IsNullOrWhiteSpace($key)) { throw 'The key file is empty.' }
try {
    $page = Invoke-RestMethod -Uri "https://api.postman.com/workspaces?limit=$Limit" `
        -Headers @{ 'X-Api-Key' = $key } -MaximumRedirection 0 -TimeoutSec 15
} catch {
    $status = [int]$_.Exception.Response.StatusCode
    if ($status) { throw "Workspace lookup failed (HTTP $status)." }
    throw 'Workspace lookup failed before receiving an HTTP response.'
} finally {
    Remove-Variable key
}
if ($null -eq $page.workspaces) { throw 'Unexpected workspace response.' }
if ($ShowDetails) {
    $page.workspaces | Select-Object name, id, type
} else {
    $page.workspaces | Group-Object type | Select-Object @{n='Type';e={$_.Name}}, Count
}
if ($page.meta.nextCursor) { Write-Warning 'Only the first page is shown.' }
