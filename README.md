# Azure Front Door Scripts

PowerShell scripts for exporting, disabling and restoring Azure Front Door
(Standard/Premium) configuration safely: export first, dry run, back up,
confirm, change, verify, and roll back if needed.

| Script | Changes Azure? | Purpose |
| --- | --- | --- |
| `Export-AzureFrontDoorConfig.ps1` | No | Exports a profile's full configuration to JSON |
| `Disable-AzureFrontDoorEndpoints.ps1` | Yes | Backs up and disables selected endpoints |
| `Restore-AzureFrontDoorEndpoints.ps1` | Yes | Restores endpoint states from a backup |

## Before you start

- Install [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) and
  [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell),
  or use PowerShell in [Azure Cloud Shell](https://learn.microsoft.com/azure/cloud-shell/overview),
  which has both.
- Sign in with `az login`.
- Your account needs read access to the profile for the export, and write access
  (for example CDN Profile Contributor) to disable or restore endpoints.

All values are passed as parameters. You don't edit the scripts, and they never
take credentials or secrets. Run `Get-Help ./<script>.ps1 -Full` for details.

## 1. Export the configuration

```powershell
./Export-AzureFrontDoorConfig.ps1 -SubscriptionId <id> -ResourceGroup <rg> -ProfileName <profile>
```

Writes to `AFD-Config-Export-<profile>-<timestamp>` in the current directory, or
to `-OutputPath`. The export covers the profile, endpoints, origin groups and
origins, rule sets and rules, routes, custom domains, security policies, and the
WAF policies those security policies reference. `00-Manifest.json` lists every file.

Any failed query stops the export, so if it says it completed, nothing is missing.

The export contains resource names, host names, custom domains and origin
addresses. Store it securely and delete copies you no longer need.

## 2. Dry run the disable

```powershell
./Disable-AzureFrontDoorEndpoints.ps1 -SubscriptionId <id> -ResourceGroup <rg> -ProfileName <profile> `
    -EndpointName endpoint-01, endpoint-02 -WhatIf
```

`-WhatIf` checks the subscription, profile and every endpoint name, and writes the
backup file, but changes nothing in Azure.

## 3. Disable the endpoints

Run the same command without `-WhatIf`. The script shows the selected endpoints,
writes `AFD-Endpoint-Backup-<timestamp>.json`, asks you to type `DISABLE`, disables
each endpoint that isn't already disabled, then reports the resulting state.

Disabling an endpoint stops it serving traffic, including custom domains on its
routes. Changes can take several minutes to propagate.

Use `-Force` to skip the typed confirmation in automation, and `-BackupPath` to
choose where the backup goes.

## 4. Roll back if needed

```powershell
./Restore-AzureFrontDoorEndpoints.ps1 -BackupFile ./AFD-Endpoint-Backup-<timestamp>.json -WhatIf
./Restore-AzureFrontDoorEndpoints.ps1 -BackupFile ./AFD-Endpoint-Backup-<timestamp>.json
```

The backup records the subscription, resource group and profile, so the restore
needs only the file. Endpoints already in their backed-up state are left alone.

This can also be ran directly using the Azure CLI in PowerShell mode, but be sure to Download any backups or exports before ending your session.
