#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Sync')]
param(
    [Parameter(Mandatory)][guid]$WorkspaceId,
    [Parameter(Mandatory)][string]$KeyFile,
    [Parameter(ParameterSetName='Sync')][switch]$Apply,
    [Parameter(Mandatory,ParameterSetName='Download')][switch]$Download
)
$ErrorActionPreference = 'Stop'
$keyPath = (Resolve-Path -LiteralPath $KeyFile).Path
Push-Location $PSScriptRoot
try {
    node hospital.mjs | Out-Host
    if ($LASTEXITCODE) { throw 'Could not regenerate artifacts from the local lab.' }
    $PSBoundParameters['KeyFile'] = $keyPath
    ./Sync-Postman.ps1 -Name hospital @PSBoundParameters
} finally { Pop-Location }
