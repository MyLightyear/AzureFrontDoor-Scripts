# Azure Front Door Scripts

Two PowerShell scripts for reviewing and managing Azure Front Door (Standard/Premium) configurations.

## Before you start

- Install [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) and [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell).
- Sign in:

  ```powershell
  az login
  ```

- Make sure your Azure account has access to the subscription and resource group you will use.
- Run the scripts from the repository directory.

## Configure the scripts

Both scripts use values near the top of the file.

Set:

- `SubscriptionId`
- `ResourceGroup`
- `ProfileName`

Do not enter credentials or secrets in these files.

---

## Export a Front Door configuration

`Export-AzureFrontDoorConfig.ps1` queries Azure and writes the results to JSON files. It does not change any Azure resources.

Run it with:

```powershell
pwsh ./Export-AzureFrontDoorConfig.ps1
```

The files are saved under `AFD-Config-Export` in the current directory. The export includes:

- Front Door profile
- Endpoints
- Origin groups and origins
- Rule sets and rules
- Routes
- Custom domains
- Security policies

The output can include subscription information, resource names, host names, custom domains, origin addresses, and route settings. Keep the export files in a secure location and remove copies when they are no longer needed.

---

## Disable endpoints

`Disable-AzureFrontDoorEndpoints.ps1` can back up and disable one or more endpoints in a Front Door profile.

Before running it, edit the configuration section:

```powershell
$SubscriptionId = "SUBSCRIPTION-ID"
$ResourceGroup = "RESOURCE GROUP NAME"
$ProfileName = "Azure Front Door Profile Name"

$EndpointNames = @(
    "endpoint-01-example"
    "endpoint-02-example"
)
```

Replace the example endpoint names with the endpoint names you want to manage.

### Check the planned changes

Keep `$DryRun` set to `$true` for a non-destructive run:

```powershell
$DryRun = $true
```

Then run:

```powershell
pwsh ./Disable-AzureFrontDoorEndpoints.ps1
```

This verifies the profile and endpoint names and creates a backup of the selected endpoints' current states. It does not disable anything.

### Disable the endpoints

After confirming that the selected endpoint names are correct:

1. Set `$DryRun = $false`.
2. Run the script.
3. Review the selected endpoints.
4. Type `DISABLE` at the confirmation prompt.

The script disables each selected endpoint that is not already disabled, then checks and prints the resulting enabled state.

The backup is saved in the current directory as `AFD-Endpoint-Backup-<timestamp>.json`.

These scripts can also be used with the Azure CLI from the portal, if you don't have the local tools installed.
