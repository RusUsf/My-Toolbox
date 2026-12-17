#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'Suite')]
param(
    # Suites to run. Core is fast and offline. Absent labs report SKIP.
    [Parameter(ParameterSetName = 'Suite')]
    [ValidateSet('Core', 'OpenAPI', 'Playwright', 'Docker', 'Gateway', 'Postman', 'HospitalLab')]
    [string[]]$Suite = 'Core',
    # Every suite, in the order above.
    [Parameter(ParameterSetName = 'All')]
    [switch]$All
)
$ErrorActionPreference = 'Stop'

Push-Location (Split-Path $PSScriptRoot)
try {
    foreach ($name in 'Core', 'OpenAPI', 'Playwright', 'Docker', 'Gateway', 'Postman', 'HospitalLab') {
        if ($All -or $name -in $Suite) {
            & "$PSScriptRoot/$name.Tests.ps1"
        }
    }
} finally { Pop-Location }
