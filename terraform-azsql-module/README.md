
### SQL Server and databdase deployment 

The structure is designed to facilitate the need to deploy multiple databases in multiple locations. They have the following configurations:

1. Azure SQL Database(s) - Microsoft.SQL/servers/databases
1. Tagging
    1. Identical Tags are Applied to the Following Resources:
        1. Server
        1. Database
        1. Private Endpoints

### External Dependencies

This contains a list of Azure resources that must be created prior to deployment of this infrastructure.

1. **Resource Group:** The resource group that will contain the SQL Server and all child objects associated with it.

## Naming Convention

See naming convention documentation for additional information regarding the current naming convention.

- Resource Group: `<subscription>-<region>-asql-<malcode>-<index 1..n>`
- Azure SQL DBs: `<subscription>-<region>-asql-<malcode>-<index 1..n>`
- Private Endpoints: `<sqlservername>-pep`

#### Dynamic Naming

| Name | Description |
|---|---|
| region | location name for the naming for the Resource Group |
| subscription | subscription name for the naming for the Resource |
| malcode | malcode name for the naming for the Resource |
| service | service name for the naming for the Resource |
| prefix | Prefix for testing |
| lob | lob name for the naming for the Resource |
| appname | App name for the naming for the Resource |

### Azure Resource Naming Interpolation Variables

| Name | Description |
|---|---|
| environment | The environment name |
| name_serial | 3 digit suffix serial number. Empty or -###. include dash at the beginning like -001, -002, etc. |
| onboarding_name | The Onboarding Name used for all SQL Databases to be deployed |
| zoning | The Security Zone that the Private Endpoint will be deployed to |

### Resource Groups

This defines the resource group(s) that will be targeted for SQL Server Deployment. It uses the naming module to generate the appropriate names based on the inputs below. There should be one per region.

| Name | Description |
|---|---|
| name  | The naming convention used inside of the naming module |
| region | The region that the resource group will be created in |


### SQL Configurations

| Name | Description |
|---|---|
| enable_private_endpoint              | Enables private endpoint                  |
| diagnostic_settings                  | Diagnostic Settings for the SQL Database. |
| minimum_tls_version                  | 1.2                                       |
| public_network_access_enabled        | false                                     |
| outbound_network_restriction_enabled | false                                     |
| connection_policy                    | Default     false                         |
| identity                             | false                                     |


### SQL Configurations failovergroup
| Name | Description |
|---|---|
| failovergroup                        | enable failover group                      |
| add database in failover group       | Option to add/remove db in failover group  |
| Can failover/force failover          | Manual or force failover options           |

### SQL Database Variables

| Name | Description |
|---|---|
| index | The index of the SQL server to deploy a SQL Database to. |
| db_name | Name of the SQL Database. |
| administrator_login | The username for the admin login for SQL. The password will be randomly generated. |
| location | The Azure Region that will be deployed to. |
| sku_name | The Azure SKU for the SQL Database. |
| tags | A map object containing all of the tags for the database.  |

### SQL Database Point-in-Time-Restore Variables

| Name | Description |
|---|---|
| index | The index of the SQL server to deploy the SQL Database to. |
| db_server_name | Name of the SQl Server to deploy the SQL Database to. |
| database_name | Name of the SQL Database. |
| name | Name of the SQL Databse to restore from. |
| point_in_time_restore | UTC time |
| source_database_name | Name of the database to restore |
| sku_name | The Azure SKU for the SQL Database. |


### Restore SQL Database Variables

| Name | Description |
|---|---|
| index | The index of the SQL server to deploy the SQL Database to. |
| db_server_name | Name of the SQl Server to deploy the SQL Database to. |
| name | Name of the SQL Databse. |
|  | The Azure Subscription ID that will be deployed to. |
| resourcegroup | The Azure Resource Group that will be deployed to. |
| sku_name | The Azure SKU for the SQL Database. |
| deleted_database | Name of the deleted database |
| sqlserver_name_deletedatabase| Servername of deleted database |

### Recovery SQL Database Variables

| Name | Description |
|---|---|
| index | The index of the SQL server to deploy the SQL Database to. |
| db_server_name | Name of the SQl Server to deploy the SQL Database to. |
| name | Name of the SQL Databse. |
| subscription_id | The Azure Subscription ID that will be deployed to. |
| resourcegroup | The Azure Resource Group that will be deployed to. |
| sku_name | The Azure SKU for the SQL Database. |
| database_to_restore | database to restore |
| sqlserver_name_restore| SQL Server from database to restore|

### Copy  SQL Database Variables

| Name | Description |
|---|---|
| index | The index of the SQL server to deploy the SQL Database to. |
| db_server_name | Name of the SQl Server to deploy the SQL Database to. |
| name | Name of the SQL Databse. |
| subscription_id | The Azure Subscription ID that will be deployed to. |
| resourcegroup | The Azure Resource Group that will be deployed to. |
| sku_name | The Azure SKU for the SQL Database. |
| database_to_copy | database copy  |
| sqlserver_name_copy| SQL Server from database to copy from|
| subscription_id| subscription_id where database is residing|


Examples:

### SQL Server Deployment with parameters

```hcl
############################################
# Pipeline Injected Metadata
lob        = "lob"
malcode    = "tdai"
appname    = "mads"
costcenter = "6014"
env        = "englab"
userid     = "testuser"
################################################

#################################################
# Pipeline Injected Metadata (Only if available in ABoR)
dataclassification = "Internal"
networkzone        = "zone3"
drriskrating       = "Moderate"
availability       = "Moderate"
integrity          = "High"
confidentiality    = "High"
dcj                = "fake"
tforganization     = "fake"
tfworkspace        = "fake"
commit             = "fake"
############################################################

#############################################################
# AZSQL Server Specific parameters
sql_index   = "1"
location    = "eastus2"
projectid   = "00123456"
pep_vnet    = "e4001-eastus2-vnet-4"
pep_subnet  = "zone3-pe-1"
pep_vnet_rg = "base-eastus2-vnet"
tags = {
  "user" = "jas"
  "bank" = "td"
}

# AZSQL settings to enable failover group between two SQL Server.
# failover_groups = [{
#   secondary_server_index              = "1"
#   failover_group_name                 = "demofailover78"
#   databases                           = ["testdemo"], # if no database use databases = [] otherwsie databases =["ex","ex1"]
#   read_write_endpoint_failover_policy = "Manual"      # grace period is required when this policy is Automatic
#   # grace_period                        = null
# }]

# AZSQL setting with multiple failover groups
# failover_groups = [{
#   secondary_server_index              = "1"
#   failover_group_name                 = "demofailover78"
#   databases                           = [], # if no database use databases = [] otherwsie databases =["ex","ex1"]
#   read_write_endpoint_failover_policy = "Manual"      # grace period is required when this policy is Automatic
#   # grace_period                        = null
#   },
#   {
#     secondary_server_index              = "2"
#     failover_group_name                 = "demofailover789"
#     databases                           = [], # if no database use databases = [] otherwsie databases =["ex","ex1"]
#     read_write_endpoint_failover_policy = "Manual"       # grace period is required when this policy is Automatic
#     # grace_period                        = null
#   }
# ]
############################################################
# Disable/delete failover group settings using null
failover_groups = null

############################################################

#To enforce  forcefail over. This operation done during DR testing or in case of troubleshooting.
# ###################
# failover = {
#   sqlserver_name      = "e4001-eastus2-sql-tdai-1"          # Name of secondary Server
#   failover_group_name = "e4001-tdai-mads-demofailover78-fg" #failover group name 
#   force               = false                               # false means failover and true mean forcefailover
# }

##########################
# By default no failover
failover = null
#################################
```

---

## Importing Geo-Replicated SQL Servers with BYOK

When migrating Azure SQL resources to Terraform Cloud where:

- **BYOK (Bring Your Own Key / Transparent Data Encryption with CMK)** is enabled on the primary server
- **Geo-replication** is configured (primary + secondary server in different regions), using either a **Failover Group** or an **Active Geo-Replication** secondary database (`create_mode = "OnlineSecondary"`)
- The **same BYOK key** is shared between primary and secondary servers (copied from primary to secondary via `azapi_resource_action.update_azurekey`)

You must follow the sequence below. Importing in the wrong order will cause Terraform to detect spurious diffs (especially `create_mode` and `creation_source_database_id` which are write-only at creation time) and may attempt to destroy and recreate the secondary database.

### Prerequisites

Before running any `terraform import` commands:

1. Ensure both the primary and secondary SQL servers already exist in Azure with BYOK enabled and the key already copied.
2. Ensure you are authenticated (`az login`) and have the correct subscription context (`az account set --subscription <id>`).
3. Confirm the secondary server has the BYOK key assigned: `az sql server tde-key show --server <secondary-server-name> --resource-group <secondary-rg>`.
4. Run `terraform init` in each workspace before importing.

### Import Sequence

**Step 1 — Import the Primary SQL Server workspace** (the workspace that owns `byok_secondary_servers`)

Run these commands in the **primary server workspace** (in order):

```bash
# 1a. Resource group (only if created by this module; skip if pre-existing)
terraform import 'azurerm_resource_group.this[0]' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>

# 1b. User Assigned Identity for BYOK (primary server)
terraform import 'azurerm_user_assigned_identity.this[0]' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-<PRIMARY_SERVER_NAME>

# 1c. Primary SQL Server
terraform import 'azurerm_mssql_server.this' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>

# 1d. Private Endpoint for primary SQL Server
terraform import 'azurerm_private_endpoint.this' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Network/privateEndpoints/<PRIMARY_SERVER_NAME>-pep

# 1e. Extended Auditing Policy for primary SQL Server
terraform import 'azurerm_mssql_server_extended_auditing_policy.this' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/extendedAuditingSettings/default

# 1f. Diagnostic settings for primary SQL Server (master database)
terraform import 'azurerm_monitor_diagnostic_setting.this' \
  "/subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/databases/master|AZSQL_Audit"

# 1g. BYOK key-copy action (copies primary BYOK key to secondary server).
#     Import using the secondary server's full resource ID.
#     This action is idempotent (PUT); it will safely re-run on subsequent applies.
terraform import 'azapi_resource_action.update_azurekey[0]' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>

# 1h. Failover Group (must be imported AFTER both primary and secondary servers
#     are present in Azure — import here once primary workspace is fully imported)
terraform import 'azurerm_mssql_failover_group.fg[0]' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/failoverGroups/<FAILOVER_GROUP_NAME>
```

**Step 2 — Import the Secondary SQL Server workspace**

The secondary server is managed by a **separate workspace** using the same `core-azsql-server` module but with `byok_secondary_servers = null` and the BYOK key already present from Step 1g.

```bash
# 2a. Resource group for secondary server
terraform import 'azurerm_resource_group.this[0]' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>

# 2b. User Assigned Identity for BYOK (secondary server)
terraform import 'azurerm_user_assigned_identity.this[0]' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-<SECONDARY_SERVER_NAME>

# 2c. Secondary SQL Server
#     NOTE: The TDE key is already set on the secondary server (copied in Step 1g).
#     The azurerm provider will read the transparent_data_encryption_key_vault_key_id
#     from Azure automatically during import.
terraform import 'azurerm_mssql_server.this' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>

# 2d. Private Endpoint for secondary SQL Server
terraform import 'azurerm_private_endpoint.this' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Network/privateEndpoints/<SECONDARY_SERVER_NAME>-pep

# 2e. Extended Auditing Policy for secondary SQL Server
terraform import 'azurerm_mssql_server_extended_auditing_policy.this' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/extendedAuditingSettings/default

# 2f. Diagnostic settings for secondary SQL Server
terraform import 'azurerm_monitor_diagnostic_setting.this' \
  "/subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/databases/master|AZSQL_Audit"
```

**Step 3 — Import the Primary Database workspace**

```bash
# 3a. Primary database (create_mode = "Default")
terraform import 'azurerm_mssql_database.this' \
  /subscriptions/<PRIMARY_SUBSCRIPTION_ID>/resourceGroups/<PRIMARY_RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/databases/<APPNAME>-<DBNAME>
```

**Step 4 — Import the Secondary (Geo-Replicated) Database workspace**

> **Critical**: Import the primary database (Step 3) before importing the secondary database.
> The secondary database module sets `geo_replication` which references the primary server.

```bash
# 4a. Secondary (geo-replicated) database (create_mode = "OnlineSecondary").
#     After import, 'create_mode' and 'creation_source_database_id' are NOT returned
#     by the Azure GET API. The lifecycle ignore_changes block in core-azsql-database
#     prevents Terraform from detecting a ForceNew diff on these fields.
terraform import 'azurerm_mssql_database.this' \
  /subscriptions/<SECONDARY_SUBSCRIPTION_ID>/resourceGroups/<SECONDARY_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/databases/<APPNAME>-<DBNAME>
```

### Post-Import Verification

After completing all imports, run `terraform plan` in each workspace **before** running `terraform apply`. The expected outcome for each workspace is **no planned changes** (or only harmless metadata updates such as tags).

Key things to verify:

| Check | Expected Outcome |
|---|---|
| Primary server TDE key | `transparent_data_encryption_key_vault_key_id` matches Key Vault key URI |
| Secondary server TDE key | Same key URI as primary (copied by `update_azurekey`) |
| `azapi_resource_action.update_azurekey` | Will re-run on next `apply` (idempotent PUT — safe) |
| Primary database `create_mode` | No diff (ignored via `lifecycle.ignore_changes`) |
| Secondary database `create_mode` | No diff (ignored via `lifecycle.ignore_changes`) |
| Failover group partner server | Points to secondary server ID |

### Common Import Errors

| Error | Cause | Resolution |
|---|---|---|
| `Error: Invalid import id` for `azurerm_monitor_diagnostic_setting` | The import ID requires a pipe (`\|`) separator between resource ID and setting name | Use the format `<resource_id>\|<setting_name>` (pipe character between resource ID and diagnostic setting name) |
| `Error: cannot import non-existent remote object` for `azapi_resource_action.update_azurekey` | Secondary server ID is wrong or the key hasn't been copied yet | Verify secondary server exists and run Step 1g manually before importing |
| `Plan shows ForceNew for azurerm_mssql_database.this` | `create_mode` diff after import | Ensure you are using the updated `core-azsql-database` module that includes `lifecycle { ignore_changes = [create_mode, ...] }` |
| `Plan shows replacement for azurerm_mssql_server.this` on secondary | `transparent_data_encryption_key_vault_key_id` mismatch | Verify the BYOK key URI in the secondary server's tfvars matches the key that was copied in Step 1g |
| Secondary database import fails with dependency error | Primary database not yet imported | Always import primary database (Step 3) before secondary database (Step 4) |