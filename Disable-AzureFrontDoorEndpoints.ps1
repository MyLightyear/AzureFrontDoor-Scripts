# ============================================================
# Azure Front Door - Bulk Endpoint Disable
# PowerShell 7 / Azure CLI
# ============================================================

$ErrorActionPreference = "Stop"

# ---------------- CONFIGURATION ----------------

$SubscriptionId = "SUBSCRIPTION-ID"

$ResourceGroup = "RESOURCE GROUP NAME"

$ProfileName = "Azure Front Door Profile Name"

# Add the endpoint names you want to disable.
$EndpointNames = @(
    "endpoint-01-example"
    "endpoint-02-example"
    )

# Set to $false only when ready to make changes.
$DryRun = $false

# ------------------------------------------------

function Invoke-AzCli {
    param([string[]]$Arguments)

    $result = & az @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI command failed: az $($Arguments -join ' ')"
    }

    return $result
}

# Check Azure CLI
if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw "Azure CLI is not installed or is not in PATH."
}

# Set subscription
Invoke-AzCli @(
    "account", "set",
    "--subscription", $SubscriptionId
) | Out-Null

# Confirm context
$Account = Invoke-AzCli @(
    "account", "show",
    "--output", "json"
) | ConvertFrom-Json

Write-Host "Subscription: $($Account.name)"
Write-Host "Subscription ID: $($Account.id)"
Write-Host "Front Door: $ProfileName"

# Validate profile
Invoke-AzCli @(
    "afd", "profile", "show",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName,
    "--output", "json"
) | Out-Null

# Retrieve existing endpoints
$AllEndpoints = Invoke-AzCli @(
    "afd", "endpoint", "list",
    "--resource-group", $ResourceGroup,
    "--profile-name", $ProfileName,
    "--output", "json"
) | ConvertFrom-Json

if (-not $EndpointNames -or
    $EndpointNames -match "^endpoint-name-") {
    throw "Replace the example endpoint names before running."
}

$SelectedEndpoints = foreach ($Name in $EndpointNames) {

    $Endpoint = $AllEndpoints |
        Where-Object { $_.name -eq $Name }

    if (-not $Endpoint) {
        throw "Endpoint not found: $Name"
    }

    $Endpoint
}

# Display current states
Write-Host "`nSelected endpoints:" -ForegroundColor Cyan

$SelectedEndpoints |
    Select-Object name, enabledState |
    Format-Table -AutoSize

# Export original states
$Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"

$BackupFile = Join-Path $PWD `
    "AFD-Endpoint-Backup-$Timestamp.json"

$SelectedEndpoints |
    Select-Object name, enabledState |
    ConvertTo-Json -Depth 5 |
    Set-Content -Path $BackupFile -Encoding utf8

Write-Host "Backup saved: $BackupFile"

# Dry run
if ($DryRun) {
    Write-Host "`nDRY RUN - No changes made." `
        -ForegroundColor Yellow
    return
}

# Explicit confirmation
$Confirmation = Read-Host `
    "Type DISABLE to disable the selected endpoints"

if ($Confirmation -cne "DISABLE") {
    Write-Host "Operation cancelled."
    return
}

# Disable endpoints
foreach ($Endpoint in $SelectedEndpoints) {

    if ($Endpoint.enabledState -eq "Disabled") {
        Write-Host "Already disabled: $($Endpoint.name)"
        continue
    }

    Write-Host "Disabling: $($Endpoint.name)" `
        -ForegroundColor Yellow

    Invoke-AzCli @(
        "afd", "endpoint", "update",
        "--resource-group", $ResourceGroup,
        "--profile-name", $ProfileName,
        "--endpoint-name", $Endpoint.name,
        "--enabled-state", "Disabled",
        "--output", "none"
    ) | Out-Null
}

# Verify resulting configuration
Write-Host "`nVerification:" -ForegroundColor Cyan

foreach ($Name in $EndpointNames) {

    $State = Invoke-AzCli @(
        "afd", "endpoint", "show",
        "--resource-group", $ResourceGroup,
        "--profile-name", $ProfileName,
        "--endpoint-name", $Name,
        "--query", "enabledState",
        "--output", "tsv"
    )

    Write-Host "$Name : $State"
}

Write-Host "`nCompleted. Check propagation and public access."