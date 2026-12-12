#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Sync')]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Name,
    [Parameter(Mandatory)][guid]$WorkspaceId,
    [Parameter(Mandatory)][string]$KeyFile,
    [Parameter(ParameterSetName='Sync')][switch]$Apply,
    [Parameter(Mandatory,ParameterSetName='Download')][switch]$Download
)
$ErrorActionPreference = 'Stop'
$keyPath = (Resolve-Path -LiteralPath $KeyFile).Path
function Invoke-LabPostman {
    param([string]$Route, [string]$Method = 'GET', $Payload)
    $params = @{
        Uri = "https://api.postman.com/$Route"
        Method = $Method
        Headers = @{ 'X-Api-Key' = (Get-Content -Raw -LiteralPath $keyPath).Trim() }
        MaximumRedirection = 0
        TimeoutSec = 30
    }
    if ($Payload) {
        $params.ContentType = 'application/json'
        $params.Body = $Payload
    }
    try { Invoke-RestMethod @params }
    catch { throw "Postman $Method failed (HTTP $([int]$_.Exception.Response.StatusCode)). Check workspace access and state before retrying." }
}

Push-Location $PSScriptRoot
try {
    $workspace = (Invoke-LabPostman "workspaces/$WorkspaceId").workspace
    if ($workspace.id -ne $WorkspaceId.ToString()) { throw 'Unexpected workspace.' }
    $dir = "output/cloud/$WorkspaceId"
    if ($Name -ne 'hospital') { $dir += "/$Name" }
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    foreach ($kind in 'collection','environment') {
        $resource = "${kind}s"
        $local = "output/$Name.postman_$kind.json"
        $raw = Get-Content $local -Raw
        $artifact = $raw | ConvertFrom-Json -AsHashtable
        $payload = '{"' + $kind + '":' + $raw + '}'
        $title = if ($kind -eq 'collection') { $artifact.info.name } else { $artifact.name }
        if (!$title) { throw "Missing name in $local" }
        $hash = (Get-FileHash $local).Hash
        $stateFile = "$dir/$kind.state.json"
        $exportPath = "$dir/$Name.postman_$kind.json"
        $state = if (Test-Path $stateFile) { Get-Content $stateFile -Raw | ConvertFrom-Json }
        $existing = @($workspace.$resource | Where-Object name -eq $title)
        if ($Download) {
            if ($existing.Count -ne 1 -or ($state -and $state.uid -ne $existing[0].uid)) {
                throw "Expected one matching $kind in this workspace. Check the name and identity."
            }
            $remote = (Invoke-LabPostman "$resource/$($existing[0].uid)").$kind
            $remote | ConvertTo-Json -Depth 80 | Set-Content $exportPath
            [pscustomobject]@{ Resource = $title; Action = 'Download'; Export = $exportPath }
            continue
        }
        $action = 'Create'
        if ($state) {
            if ($existing.Count -ne 1 -or $existing[0].uid -ne $state.uid) {
                throw "Workspace $kind no longer matches saved identity. Review it before syncing."
            }
            $uid = $state.uid
            $remote = (Invoke-LabPostman "$resource/$uid").$kind
            $revision = if ($kind -eq 'collection') { $remote.info.updatedAt } else { $remote.updatedAt }
            if ($state.revision -and $revision -ne $state.revision) {
                throw "Remote $kind changed. Review desktop edits before syncing."
            }
            $action = if ($hash -eq $state.hash) { 'Unchanged' } else { 'Update' }
        } elseif ($existing.Count) {
            throw "A $kind with this name already exists. No saved identity, refusing to overwrite."
        }
        if (!$Apply) {
            [pscustomobject]@{ Kind = $kind; Resource = $title; Plan = $action }
            continue
        }
        if ($action -eq 'Create') {
            $created = (Invoke-LabPostman "${resource}?workspace=$WorkspaceId" POST $payload).$kind
            $uid = $created.uid
            if (!$uid) { throw "Create returned no $kind UID." }
            @{ uid = $uid; hash = $hash } | ConvertTo-Json | Set-Content $stateFile
        } elseif ($action -eq 'Update') {
            if (!$state.revision) { throw "No remote revision for $kind. Review manually." }
            $null = Invoke-LabPostman "$resource/$uid" PUT $payload
        }
        if ($action -ne 'Unchanged') { $remote = (Invoke-LabPostman "$resource/$uid").$kind }
        $actual = if ($kind -eq 'collection') { $remote.info.name } else { $remote.name }
        if ($actual -ne $title) { throw "Unexpected $kind returned." }
        $revision = if ($kind -eq 'collection') { $remote.info.updatedAt } else { $remote.updatedAt }
        $remote | ConvertTo-Json -Depth 80 | Set-Content $exportPath
        @{ uid = $uid; hash = $hash; revision = $revision } | ConvertTo-Json | Set-Content $stateFile
        [pscustomobject]@{ Resource = $title; Action = $action; Uid = $uid; Export = $exportPath }
    }
} finally { Pop-Location }
