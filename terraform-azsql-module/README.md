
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