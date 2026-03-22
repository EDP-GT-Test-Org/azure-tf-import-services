#########################################
# - AZSQL Database deployment 
########################################## 

provider "azurerm" {
  features {

  }
}
locals {

  full_dbname     = format("%s-%s", var.appname, var.databasename)
  full_servername = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, var.location, var.malcode, var.sqlserver_index)

  # create_mode values for pointIntimerestore,Restore,Recovery and Copy
  create_mode = var.restore_point_in_time == null ? (var.restore_database == null ? (var.recover_database == null ? (var.copy_database == null ? (var.geo_replication == null ? "Default" : "OnlineSecondary") : "Copy") : "Recovery") : "Restore") : "PointInTimeRestore"

  # Get the list of restorable_dropped_database_ids
  dropped_db_ids       = var.restore_database == null ? null : data.azurerm_mssql_server.restore[0].restorable_dropped_database_ids
  valid_dropped_db_ids = var.restore_database == null ? [] : [for id in local.dropped_db_ids : id if contains(split("/", replace(id, ",", "/")), var.restore_database.deleted_database)]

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

  management_subscription_id   = lookup(local.management_subscriptions, var.env).id
  management_subscription_name = lookup(local.management_subscriptions, var.env).name
  diagnostic_settings_name     = "AZSQL"
  #Common tags for SQL Server
  common_tags = {
    lob                  = var.lob
    malcode              = var.malcode
    costcenter           = var.costcenter
    env                  = var.env
    location             = var.location
    dataclassification   = var.dataclassification
    zone                 = data.azurerm_mssql_server.this.tags.zone
    networkzone          = "zone3"
    networksubzone       = contains(["3"], substr(local.management_subscription_name, 1, 1)) ? "pci" : "general"
    drriskrating         = var.drriskrating
    availability         = var.availability
    confidentiality      = var.confidentiality
    integrity            = var.integrity
    dcj                  = var.dcj
    tforganization       = var.tforganization
    tfworkspace          = var.tfworkspace
    commit               = var.commit
    userid               = var.userid
    platformdeployedfrom = "EDP 2.0"
  }
}

provider "azurerm" {
  features {}
  alias           = "management"
  subscription_id = local.management_subscription_id
}


provider "azurerm" {
  features {}
  alias           = "cross"
  subscription_id = var.copy_database == null ? local.management_subscription_id : var.copy_database.subscription_id
}

provider "azapi" {
  alias           = "azapi"
  subscription_id = local.management_subscription_id
}

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

#---------------------------------------
#Database information 
#----------------------------------------

data "azurerm_mssql_server" "this" {
  resource_group_name = var.sql_server_resource_group
  name                = local.full_servername
}

# For create new database
resource "azurerm_mssql_database" "this" {
  lifecycle {
    precondition {
      condition     = var.restore_database == null ? true : length(local.valid_dropped_db_ids) > 0
      error_message = "Dropped Database does not exist on server ${data.azurerm_mssql_server.this.name}"
    }
    # create_mode, creation_source_database_id and related restore fields are write-only at creation
    # time and are not returned by the Azure GET response. Ignoring changes prevents a ForceNew
    # (destroy + recreate) diff after `terraform import` is used to onboard an existing database,
    # including geo-replicated secondaries (create_mode = "OnlineSecondary").
    ignore_changes = [
      create_mode,
      creation_source_database_id,
      restore_point_in_time,
      recover_database_id,
      restore_dropped_database_id,
    ]
  }

  name                        = local.full_dbname
  server_id                   = data.azurerm_mssql_server.this.id
  collation                   = var.collation
  max_size_gb                 = var.geo_replication == null ? var.max_size_gb : null
  sku_name                    = var.sku_name
  create_mode                 = local.create_mode
  zone_redundant              = var.zone_redundant
  restore_point_in_time       = var.restore_point_in_time == null ? null : var.restore_point_in_time.point_in_time_restore
  creation_source_database_id = var.restore_point_in_time == null ? (var.copy_database == null ? (var.geo_replication == null ? null : data.azurerm_mssql_database.geo_replication_database.0.id) : data.azurerm_mssql_database.copy_database.0.id) : data.azurerm_mssql_database.point_in_time_restore.0.id
  recover_database_id         = var.recover_database == null ? null : format("%s/recoverabledatabases/%s", data.azurerm_mssql_server.recover.0.id, data.azurerm_mssql_database.recover_database.0.name)
  restore_dropped_database_id = var.restore_database == null ? null : local.valid_dropped_db_ids[0]
  tags                        = merge(var.tags, local.common_tags)
  depends_on                  = [data.azurerm_mssql_server.this]

}
############################################################
# Data block to access point_in_time_restore
data "azurerm_mssql_database" "point_in_time_restore" {
  count     = var.restore_point_in_time == null ? 0 : 1
  name      = var.restore_point_in_time.source_database_name
  server_id = data.azurerm_mssql_server.this.id # since the server id will be the same as our current server for PITR
}

#######################################################
# SQL Server info for database residing to restore 
data "azurerm_mssql_server" "recover" {
  count               = var.recover_database == null ? 0 : 1
  resource_group_name = var.recover_database.resource_group_name_restore
  name                = var.recover_database.sqlserver_name_restore
}
# Data block to restore database with different region in same subscription
data "azurerm_mssql_database" "recover_database" {
  count = var.recover_database == null ? 0 : 1
  name  = var.recover_database.database_to_restore
  # get server id using database name
  server_id = data.azurerm_mssql_server.recover.0.id

}
############################################################
# Retreive server id 
data "azurerm_mssql_server" "restore" {
  count               = var.restore_database == null ? 0 : 1
  resource_group_name = var.restore_database.resource_group_name_deleted_database
  name                = var.restore_database.sqlserver_name_deletedatabase
}

######################################################################
# Data block to copy database with different region in same subscription
data "azurerm_mssql_server" "database_to_copy" {
  count               = var.copy_database == null ? 0 : 1
  resource_group_name = var.copy_database.resource_group_name_copy
  name                = var.copy_database.sqlserver_name_copy
  provider            = azurerm.cross
}
data "azurerm_mssql_database" "copy_database" {
  count = var.copy_database == null ? 0 : 1
  name  = var.copy_database.database_to_copy
  # get server id using database name
  server_id = data.azurerm_mssql_server.database_to_copy.0.id
}

###############################################################
#geo-replication with different region in same subscription of primary server
data "azurerm_mssql_server" "geo_replication_server" {
  count               = var.geo_replication == null ? 0 : 1
  resource_group_name = var.geo_replication.source_resource_group_name
  name                = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, var.geo_replication.source_location, var.malcode, var.geo_replication.source_sqlserver_index)
}


data "azurerm_mssql_database" "geo_replication_database" {
  count     = var.geo_replication == null ? 0 : 1
  name      = local.full_dbname
  server_id = data.azurerm_mssql_server.geo_replication_server.0.id
}

#############################################################################

#----------------------------------------
# Database Diagnostic settings
#------------------------------------------
module "diagnostic_settings" {
  count   = var.enable_diagnostics ? 1 : 0
  source  = "localterraform.com/TD_PRIV_MOD_REG_ORG/core-diagnostic-settings/azurerm"
  version = "0.5.0"

  env                                     = var.env
  region                                  = var.location
  diagnostic_settings_name                = local.diagnostic_settings_name
  diagnostic_settings_eventhub_name       = null
  resource_id                             = azurerm_mssql_database.this.id
  diagnostic_settings_enabled_logs        = []
  diagnostic_settings_log_category_groups = ["allLogs"]
  diagnostic_settings_metrics             = []

}

resource "time_sleep" "deploy_completed" {
  create_duration  = "10s"
  destroy_duration = "10s"
  depends_on       = [azurerm_mssql_database.this, module.diagnostic_settings]
}

resource "null_resource" "always_run_at_end" {
  triggers = {
    timestamp = "${timestamp()}"
  }
  depends_on = [time_sleep.deploy_completed]
}

