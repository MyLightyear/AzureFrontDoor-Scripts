#Requires -Version 7.0
<#
.SYNOPSIS
Backs up and disables selected Azure Front Door (Standard/Premium) endpoints.
.DESCRIPTION
Validates the subscription, profile and endpoint names, saves the current
enabled state of each selected endpoint to a JSON backup, then disables them.
Use -WhatIf for a dry run: it validates everything and writes the backup, but
changes nothing in Azure. Restore with Restore-AzureFrontDoorEndpoints.ps1.

Disabling an endpoint stops it serving traffic, including custom domains on
its routes. Changes can take several minutes to propagate.
.PARAMETER SubscriptionId
Subscription that contains the Front Door profile.
.PARAMETER ResourceGroup
Resource group that contains the Front Door profile.
.PARAMETER ProfileName
Front Door profile name.
.PARAMETER EndpointName
Exact names of the endpoints to disable.
.PARAMETER BackupPath
Folder for the backup file. Defaults to the current directory.
.PARAMETER Force
Skips the typed DISABLE confirmation. Use only in automation.
.EXAMPLE
./Disable-AzureFrontDoorEndpoints.ps1 -SubscriptionId <id> -ResourceGroup rg-web -ProfileName afd-prod -EndpointName ep-01, ep-02 -WhatIf
Dry run: validates the names and writes a backup without disabling anything.
.EXAMPLE
./Disable-AzureFrontDoorEndpoints.ps1 -SubscriptionId <id> -ResourceGroup rg-web -ProfileName afd-prod -EndpointName ep-01, ep-02
Disables the endpoints after you type DISABLE.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$SubscriptionId,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ResourceGroup,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ProfileName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string[]]$EndpointName,

    [ValidateScript({ Test-Path -Path $_ -PathType Container })]
    [string]$BackupPath = $PWD.Path,

    [switch]$Force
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

$placeholders = @($EndpointName) + $SubscriptionId + $ResourceGroup + $ProfileName |
    Where-Object { $_ -match '-example$|^SUBSCRIPTION-ID$|^RESOURCE GROUP NAME$|^Azure Front Door Profile Name$' }
if ($placeholders) {
    throw "Replace the example values before running: $($placeholders -join ', ')"
}

$EndpointName = @($EndpointName | Select-Object -Unique)

Invoke-AzCli @('account', 'set', '--subscription', $SubscriptionId) | Out-Null
$account = Invoke-AzCli @('account', 'show', '--output', 'json') | ConvertFrom-Json

Write-Host "Subscription:    $($account.name) ($($account.id))"
Write-Host "Resource group:  $ResourceGroup"
Write-Host "Front Door:      $ProfileName"

Invoke-AzCli @(
    'afd', 'profile', 'show',
    '--resource-group', $ResourceGroup,
    '--profile-name', $ProfileName,
    '--output', 'none'
) | Out-Null

$allEndpoints = @(Invoke-AzCli @(
    'afd', 'endpoint', 'list',
    '--resource-group', $ResourceGroup,
    '--profile-name', $ProfileName,
    '--output', 'json'
) | ConvertFrom-Json)

$selected = foreach ($name in $EndpointName) {
    $endpoint = $allEndpoints | Where-Object { $_.name -eq $name }
    if (-not $endpoint) {
        throw "Endpoint not found in ${ProfileName}: $name"
    }
    $endpoint
}

Write-Host "`nSelected endpoints:" -ForegroundColor Cyan
$selected | Select-Object name, hostName, enabledState | Format-Table -AutoSize | Out-Host

# The backup is written even with -WhatIf, so a dry run also proves you can roll back.
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupFile = Join-Path $BackupPath "AFD-Endpoint-Backup-$timestamp.json"
[pscustomobject]@{
    createdAt      = (Get-Date).ToUniversalTime().ToString('o')
    subscriptionId = $account.id
    resourceGroup  = $ResourceGroup
    profileName    = $ProfileName
    endpoints      = @($selected | Select-Object name, hostName, enabledState)
} | ConvertTo-Json -Depth 5 | Set-Content -Path $backupFile -Encoding utf8 -WhatIf:$false
Write-Host "Backup saved: $backupFile"

$toDisable = @($selected | Where-Object { $_.enabledState -ne 'Disabled' })
foreach ($endpoint in @($selected | Where-Object { $_.enabledState -eq 'Disabled' })) {
    Write-Host "Already disabled: $($endpoint.name)"
}
if ($toDisable.Count -eq 0) {
    Write-Host 'Nothing to change.'
    return
}

if ($WhatIfPreference) {
    foreach ($endpoint in $toDisable) {
        $PSCmdlet.ShouldProcess("$($endpoint.name) in $ProfileName", 'Disable endpoint') | Out-Null
    }
    Write-Host "`nDry run complete. Nothing was changed." -ForegroundColor Yellow
    return
}

if (-not $Force) {
    $confirmation = Read-Host "Type DISABLE to disable $($toDisable.Count) endpoint(s) in $ProfileName"
    if ($confirmation -cne 'DISABLE') {
        Write-Host 'Cancelled. Nothing was changed.'
        return
    }
}

$changed = foreach ($endpoint in $toDisable) {
    # The typed confirmation above replaces the per-endpoint prompt; -Confirm still forces one.
    if ($PSCmdlet.ShouldProcess("$($endpoint.name) in $ProfileName", 'Disable endpoint')) {
        Write-Host "Disabling: $($endpoint.name)" -ForegroundColor Yellow
        Invoke-AzCli @(
            'afd', 'endpoint', 'update',
            '--resource-group', $ResourceGroup,
            '--profile-name', $ProfileName,
            '--endpoint-name', $endpoint.name,
            '--enabled-state', 'Disabled',
            '--output', 'none'
        ) | Out-Null
        $endpoint.name
    }
}

Write-Host "`nVerification:" -ForegroundColor Cyan
foreach ($name in $EndpointName) {
    $state = Invoke-AzCli @(
        'afd', 'endpoint', 'show',
        '--resource-group', $ResourceGroup,
        '--profile-name', $ProfileName,
        '--endpoint-name', $name,
        '--query', 'enabledState',
        '--output', 'tsv'
    )
    [pscustomobject]@{
        Endpoint     = $name
        EnabledState = $state
        Changed      = $name -in @($changed)
    }
}

Write-Host "`nDone. Propagation can take several minutes. To roll back:" -ForegroundColor Cyan
Write-Host "  ./Restore-AzureFrontDoorEndpoints.ps1 -BackupFile '$backupFile'"
