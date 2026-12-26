# =====================================================
# Azure Front Door Configuration Export
# READ-ONLY - No Azure resources are modified
# =====================================================

$SubscriptionId = "SUBSCRIPTION-ID"
$ResourceGroup   = "RESOURCE GROUP NAME"
$ProfileName     = "Azure Front Door Profile Name"

$ExportPath = Join-Path $PWD "AFD-Config-Export"

New-Item -ItemType Directory `
    -Path $ExportPath `
    -Force | Out-Null

az account set --subscription $SubscriptionId

function Export-AfdConfig {
    param(
        [string]$Name,
        [string[]]$Arguments
    )

    Write-Host "Exporting $Name..."

    $Result = & az @Arguments --output json

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to export $Name"
    }

    $Result | Out-File `
        -FilePath (Join-Path $ExportPath "$Name.json") `
        -Encoding utf8
}

# Front Door profile
Export-AfdConfig "01-Profile" @(
    "afd", "profile", "show",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

# Endpoints
Export-AfdConfig "02-Endpoints" @(
    "afd", "endpoint", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

# Origin groups
Export-AfdConfig "03-OriginGroups" @(
    "afd", "origin-group", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

# Origins
$OriginGroups = az afd origin-group list `
    --resource-group $ResourceGroup `
    --profile-name $ProfileName `
    --query "[].name" -o tsv

foreach ($Group in $OriginGroups) {

    Export-AfdConfig "Origins-$Group" @(
        "afd", "origin", "list",
        "--resource-group", $ResourceGroup,
        "--profile-name", $ProfileName,
        "--origin-group-name", $Group
    )
}

# Rule Sets
Export-AfdConfig "04-RuleSets" @(
    "afd", "rule-set", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

# Individual rules
$RuleSets = az afd rule-set list `
    --resource-group $ResourceGroup `
    --profile-name $ProfileName `
    --query "[].name" -o tsv

foreach ($RuleSet in $RuleSets) {

    Export-AfdConfig "Rules-$RuleSet" @(
        "afd", "rule", "list",
        "--resource-group", $ResourceGroup,
        "--profile-name", $ProfileName,
        "--rule-set-name", $RuleSet
    )
}

# Routes for each endpoint
$Endpoints = az afd endpoint list `
    --resource-group $ResourceGroup `
    --profile-name $ProfileName `
    --query "[].name" -o tsv

foreach ($Endpoint in $Endpoints) {

    Export-AfdConfig "Routes-$Endpoint" @(
        "afd", "route", "list",
        "--resource-group", $ResourceGroup,
        "--profile-name", $ProfileName,
        "--endpoint-name", $Endpoint
    )
}

# Custom domains
Export-AfdConfig "05-CustomDomains" @(
    "afd", "custom-domain", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

# Security policies
Export-AfdConfig "06-SecurityPolicies" @(
    "afd", "security-policy", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName
)

Write-Host ""
Write-Host "Export completed: $ExportPath"