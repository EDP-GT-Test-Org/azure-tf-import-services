#failover action using API call


provider "azurerm" {
  features {

  }
}
locals {

  management_subscriptions = {
    englab = {
      name = "e0001m"
      id   = "9f192061-a3af-48c1-822c-5670e6f38a52"
    }
    qa = {
      name = "q0001m"
      id   = "308a65cc-6f63-415a-a41f-20feb3373962"
    }
    dev = {
      name = "d0001m"
      id   = "9f28dafb-a0eb-4841-ba8f-626b22e7c985"
    }
    pat = {
      name = "n0001m"
      id   = "c5555f47-d9da-4563-bd63-246281981541"
    }
    prod = {
      name = "p0001m"
      id   = "babae2b0-db41-4e75-bb95-992245ebbcf6"
    }
  }

  terraform_client_ids = {
    englab = "1da9810c-5a61-4ef2-835b-6aa81f0e9761"
    qa     = "f22798a9-3e13-460f-885f-d266a56466c1"
    dev    = "671bb9bd-79e3-49c6-b462-6190171e3ff7"
    pat    = "1258a951-d651-4339-b51a-8fd30ef58a8c"
    prod   = "d9f39205-9e28-43be-ae25-46c1e40b44d6"
  }

  management_subscription_id   = lookup(local.management_subscriptions, var.env).id
  management_subscription_name = lookup(local.management_subscriptions, var.env).name
  sqlserver_name           = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, var.location, var.malcode, var.sqlserver_index)

}

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

data "azurerm_mssql_server" "sqlserver_name" {
  name                = local.sqlserver_name
  resource_group_name = var.sql_server_resource_group
}


# force failover of the Azure SQL Server
resource "azapi_resource_action" "failover" {
  count       = var.failover == null ? 0 : 1
  resource_id = "${data.azurerm_mssql_server.sqlserver_name.id}/failoverGroups/${var.failover.failover_group_name}"
  type        = "Microsoft.Sql/servers/failoverGroups@2023-05-01-preview"
  action      = var.failover.force ? "forceFailoverAllowDataLoss" : "failover"
}

resource "azapi_resource_action" "delete_databases" {
  count       = var.delete_replicadatabase == null ? 0 : 1
  resource_id = "${data.azurerm_mssql_server.sqlserver_name.id}/databases/${var.delete_replicadatabase}"
  type        = "Microsoft.Sql/servers/databases@2023-05-01-preview"
  method      =  "DELETE"
}

