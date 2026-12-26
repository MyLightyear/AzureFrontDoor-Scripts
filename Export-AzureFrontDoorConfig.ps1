#Requires -Version 7.0
<#
.SYNOPSIS
Exports an Azure Front Door (Standard/Premium) profile's configuration to JSON.
.DESCRIPTION
Read-only: queries Azure and writes JSON files. No Azure resources are changed.
Exports the profile, endpoints, origin groups and origins, rule sets and rules,
routes, custom domains, security policies, and the WAF policies they reference.
Any failed query stops the export, so a completed export is a complete one.
.PARAMETER SubscriptionId
Subscription that contains the Front Door profile.
.PARAMETER ResourceGroup
Resource group that contains the Front Door profile.
.PARAMETER ProfileName
Front Door profile name.
.PARAMETER OutputPath
Folder for the export. Defaults to AFD-Config-Export-<profile>-<timestamp> in the current directory.
.EXAMPLE
./Export-AzureFrontDoorConfig.ps1 -SubscriptionId <id> -ResourceGroup rg-web -ProfileName afd-prod
#>
[CmdletBinding()]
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

    [string]$OutputPath = (Join-Path $PWD.Path "AFD-Config-Export-$ProfileName-$(Get-Date -Format 'yyyyMMdd-HHmmss')")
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

function Export-AfdItem {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$Arguments
    )
    Write-Host "Exporting $Name..."
    $json = Invoke-AzCli ($Arguments + @('--output', 'json'))
    $file = Join-Path $OutputPath "$Name.json"
    $json | Set-Content -Path $file -Encoding utf8
    $script:Exported.Add([pscustomobject]@{ Item = $Name; File = (Split-Path $file -Leaf) })
}

function Get-AfdName {
    param([Parameter(Mandatory)][string[]]$Arguments)
    @(Invoke-AzCli ($Arguments + @('--query', '[].name', '--output', 'tsv')) | Where-Object { $_ })
}

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'Azure CLI is not installed or is not in PATH.'
}

$common = @('--resource-group', $ResourceGroup, '--profile-name', $ProfileName)
$script:Exported = [System.Collections.Generic.List[object]]::new()

Invoke-AzCli @('account', 'set', '--subscription', $SubscriptionId) | Out-Null
New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null

Export-AfdItem '01-Profile'      (@('afd', 'profile', 'show') + $common)
Export-AfdItem '02-Endpoints'    (@('afd', 'endpoint', 'list') + $common)
Export-AfdItem '03-OriginGroups' (@('afd', 'origin-group', 'list') + $common)

foreach ($group in Get-AfdName (@('afd', 'origin-group', 'list') + $common)) {
    Export-AfdItem "03-Origins-$group" (@('afd', 'origin', 'list', '--origin-group-name', $group) + $common)
}

Export-AfdItem '04-RuleSets' (@('afd', 'rule-set', 'list') + $common)
foreach ($ruleSet in Get-AfdName (@('afd', 'rule-set', 'list') + $common)) {
    Export-AfdItem "04-Rules-$ruleSet" (@('afd', 'rule', 'list', '--rule-set-name', $ruleSet) + $common)
}

foreach ($endpoint in Get-AfdName (@('afd', 'endpoint', 'list') + $common)) {
    Export-AfdItem "05-Routes-$endpoint" (@('afd', 'route', 'list', '--endpoint-name', $endpoint) + $common)
}

Export-AfdItem '06-CustomDomains'    (@('afd', 'custom-domain', 'list') + $common)
Export-AfdItem '07-SecurityPolicies' (@('afd', 'security-policy', 'list') + $common)

# Security policies only reference their WAF policies, so export the WAF policies themselves.
$wafPolicyIds = @(Invoke-AzCli (@('afd', 'security-policy', 'list') + $common + @(
    '--query', '[].parameters.wafPolicy.id', '--output', 'tsv'
)) | Where-Object { $_ } | Select-Object -Unique)
foreach ($wafPolicyId in $wafPolicyIds) {
    $wafName = ($wafPolicyId -split '/')[-1]
    Export-AfdItem "08-WafPolicy-$wafName" @('resource', 'show', '--ids', $wafPolicyId)
}

$script:Exported | ConvertTo-Json | Set-Content -Path (Join-Path $OutputPath '00-Manifest.json') -Encoding utf8

Write-Host ''
Write-Host "Export completed: $($script:Exported.Count) items in $OutputPath"
Write-Host 'The export contains resource names, host names and origin addresses. Store it securely.'
