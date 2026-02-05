Microsoft.SQL/servers - SQL Server Deployment
Deployment
Deployed Services
This module deploys Azure SQL Server(s).

Terraform Documentation:

https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/mssql_server

Azure SQL Server(s) - Microsoft.SQL/servers
This contains a list of Azure resources that must be created prior to deployment of this composition.

Resource Group: The resource group that will contain the SQL Server as well as any Databases associated with it.
Naming Convention
See naming convention documentation for additional information regarding the current naming convention.

Azure SQL Server: <subscription>-<region>-sql-malcode-<index 1..n>
Input Parameters
Index number
security_principal_name
security_principal_id
location
administrator_login
server_name
sku_name
tags