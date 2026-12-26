#Requires -Version 7.0
<#
.SYNOPSIS
Restores Azure Front Door endpoint enabled states from a backup file.
.DESCRIPTION
Reads a backup written by Disable-AzureFrontDoorEndpoints.ps1 and sets each
endpoint back to the enabled state it had when the backup was taken. The
subscription, resource group and profile come from the backup file.
Endpoints already in their backed-up state are left alone.
.PARAMETER BackupFile
Path to an AFD-Endpoint-Backup-<timestamp>.json file.
.EXAMPLE
./Restore-AzureFrontDoorEndpoints.ps1 -BackupFile ./AFD-Endpoint-Backup-20261226-204100.json -WhatIf
Shows what would be restored without changing anything.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
    [string]$BackupFile
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-AzCli {
    param([Parameter(Mandatory)][string[]]$Arguments)

    $result = & az @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI command failed (exit $LASTEXITCODE): az $($Arguments -join ' ')"
    }
    $result
}

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'Azure CLI is not installed or is not in PATH.'
}

$backup = Get-Content -Path $BackupFile -Raw | ConvertFrom-Json
foreach ($property in 'subscriptionId', 'resourceGroup', 'profileName', 'endpoints') {
    if (-not $backup.PSObject.Properties[$property]) {
        throw "Backup file is missing '$property'. Was it written by Disable-AzureFrontDoorEndpoints.ps1?"
    }
}

Invoke-AzCli @('account', 'set', '--subscription', $backup.subscriptionId) | Out-Null
Write-Host "Restoring $(@($backup.endpoints).Count) endpoint(s) in $($backup.profileName) from backup taken $($backup.createdAt)"

foreach ($endpoint in @($backup.endpoints)) {
    $current = Invoke-AzCli @(
        'afd', 'endpoint', 'show',
        '--resource-group', $backup.resourceGroup,
        '--profile-name', $backup.profileName,
        '--endpoint-name', $endpoint.name,
        '--query', 'enabledState',
        '--output', 'tsv'
    )

    $status = 'Unchanged'
    if ($current -ne $endpoint.enabledState) {
        $status = 'Skipped'
        if ($PSCmdlet.ShouldProcess("$($endpoint.name) in $($backup.profileName)", "Set enabled state to $($endpoint.enabledState)")) {
            Invoke-AzCli @(
                'afd', 'endpoint', 'update',
                '--resource-group', $backup.resourceGroup,
                '--profile-name', $backup.profileName,
                '--endpoint-name', $endpoint.name,
                '--enabled-state', $endpoint.enabledState,
                '--output', 'none'
            ) | Out-Null
            $status = 'Restored'
        }
    }

    [pscustomobject]@{
        Endpoint      = $endpoint.name
        BeforeRestore = $current
        Target        = $endpoint.enabledState
        Status        = $status
    }
}
