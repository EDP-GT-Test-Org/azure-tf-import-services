# - 
# - AZSQL Lock Module for preventing deletion of Azure SQL resources
# - 

provider "azurerm" {
  features {}
}

data "azurerm_subscription" "current" {
}

# datablock for sql server
data "azurerm_mssql_server" "this" {
  name                = var.sql_server_name
  resource_group_name = var.sql_resource_group_name
}

# Lock for SQL Server
resource "azurerm_management_lock" "mssql_server_lock" {
  name       = "server-lock"
  scope      = data.azurerm_mssql_server.this.id
  lock_level = "CanNotDelete"
  notes      = "Locked SQL Server ${var.sql_server_name}"
  lifecycle {
    precondition {
      condition     = can(regex(".*${var.malcode}.*", var.sql_server_name))
      error_message = "The server name ${var.sql_server_name} must contain the malcode identifier ${var.malcode}"
    }
  }
}


# Lock for databases
resource "azurerm_management_lock" "azsql_db_lock" {
  count      = var.database_names == null ? 0 : length(var.database_names)
  name       = "${var.database_names[count.index]}-lock"
  scope      = "${data.azurerm_mssql_server.this.id}/databases/${var.database_names[count.index]}"
  lock_level = "CanNotDelete"
  notes      = "Locked DB ${var.database_names[count.index]}"
}



