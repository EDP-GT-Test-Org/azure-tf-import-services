####################################
# - AZSQL Server Deployment 
####################################


provider "azurerm" {
  features {
    key_vault {

      recover_soft_deleted_keys = true

    }

  }
}
locals {

  iam_control_branch = "main"
  iam_service_name   = "asql"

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
  byok_secondary_server_subscription_id = var.byok_secondary_servers == null ? null : data.azurerm_subscriptions.byok_secondary[0].subscriptions[0].subscription_id
  management_subscription_name = lookup(local.management_subscriptions, var.env).name
  log_analytics_rg_name        = "base-eastus2-oms"
  log_analytics_name           = format("%stdbankoms", substr(local.management_subscription_name, 0, 1))
  log_analytics_id             = format("/subscriptions/%s/resourceGroups/%s/providers/Microsoft.OperationalInsights/workspaces/%s", local.management_subscription_id, local.log_analytics_rg_name, local.log_analytics_name)
  split_subnet                 = split("-", var.pep_subnet)

  #Common tags for SQL Server
  common_tags = {
    lob                  = var.lob
    malcode              = var.malcode
    appname              = var.appname
    costcenter           = var.costcenter
    env                  = var.env
    location             = var.location
    dataclassification   = var.dataclassification
    zone                 = format("%s-%s-%s-%s", var.zone, "sqlserver", var.malcode, local.split_subnet[length(local.split_subnet) - 1])
    networkzone          = "zone3"
    networksubzone       = contains(["3"], substr(data.azurerm_subscription.current.display_name, 1, 1)) ? "pci" : "general"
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
  secondary_location       = var.location == "eastus2" ? "centralus" : "eastus2"
  sqlserver_name           = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, var.location, var.malcode, var.sqlserver_index)
  diagnostic_settings_name = "AZSQL_Audit"
  service_name             = "asql"

  #####################################
  # Active Directory group 
  ######################################
  lower_env                = ["englab", "qa"]
  default_enterprise_admin = contains(local.lower_env, var.env) ? format("AZ_ASQL_EnterpriseAdmin_%s", upper(var.env)) : "AZ_ASQL_EnterpriseAdmin"
  login_username           = local.default_enterprise_admin
  hcv_auth_role      = "azcld-terraform"
  hcv_auth_resource  = "https://management.azure.com/"
  terraform_location = data.external.azure_imds_info.result.location
  hcv_url            = "https://vault-${substr(local.terraform_location, 0, 1)}.${var.env}.azure.td.com"
  cmk_id_local      = format("%s-%s-byokv1", data.azurerm_subscription.current.display_name, var.location)
  # BYOK Consumers
  default_consumer = [{

    identity     = var.byok == true ? azurerm_user_assigned_identity.this[0].principal_id : null
    subscription = data.azurerm_subscription.current.display_name
    location     = var.location
  }]

  secondary_server_consumers = var.byok_secondary_servers == null ? [] : [for i, x in var.byok_secondary_servers : {
    identity     = data.azurerm_user_assigned_identity.secondary_byok[i].principal_id
    subscription = data.azurerm_subscription.current.display_name
    location     = var.location
  }]

  secondary_server_consumers1 = var.byok_secondary_servers == null ? [] : [for i, x in var.byok_secondary_servers : {
    identity     = azurerm_user_assigned_identity.this[0].principal_id
    subscription = var.byok_secondary_servers[i].subscription_name
    location     = var.byok_secondary_servers[i].location
  }]

  # Tags
  dbs_to_tag = var.failover_groups == null? []: flatten([for i, fg in var.failover_groups: formatlist("%s/databases/%s",data.azurerm_mssql_server.failover_secondary[i].id, fg.databases)])

  #Declaration of the resource group name with a condition 
  resource_group_name = var.existing_resource_group != null ? var.existing_resource_group : local.sqlserver_name
}

data "azurerm_mssql_server" "byok_secondary_servers" {
  provider            = azurerm.byok_secondary
  count               = var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)
  resource_group_name = format("%s-%s-sql-%s-%s", var.byok_secondary_servers[count.index].subscription_name, var.byok_secondary_servers[count.index].location, var.malcode, var.byok_secondary_servers[count.index].server_index)
  name                = format("%s-%s-sql-%s-%s", var.byok_secondary_servers[count.index].subscription_name, var.byok_secondary_servers[count.index].location, var.malcode, var.byok_secondary_servers[count.index].server_index)
}


provider "azurerm" {
  features {}
  alias           = "management"
  subscription_id = local.management_subscription_id
}

provider "azurerm" {
  features {}
  alias = "byok_secondary"
  subscription_id = var.byok_secondary_servers == null ? null : local.byok_secondary_server_subscription_id
}

provider "azapi" {
  alias           = "azapi"
  subscription_id = local.management_subscription_id
}

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

data "azurerm_subscriptions" "byok_secondary" {
  count                 = var.byok_secondary_servers != null ? 1 : 0
  display_name_contains =  var.byok_secondary_servers[0].subscription_name
}

# ------------------------------------------------
# Resource group
#-------------------------------------------------
resource "azurerm_resource_group" "this" {
  count    = var.existing_resource_group == null ? 1 : 0
  name     = local.resource_group_name
  location = var.location
  tags     = merge(var.tags, local.common_tags)
}
# ------------------------------------------------
# Password generation 
#-------------------------------------------------
resource "random_password" "admin_password" {
  length      = 16
  special     = true
  min_numeric = 4
  min_upper   = 2
  min_special = 2
}

####################################################
# SQL Server configuration
#####################################################
resource "azurerm_mssql_server" "this" {
  name                                 = local.sqlserver_name
  resource_group_name                  = local.resource_group_name
  location                             = var.location
  version                              = var.sql_version
  administrator_login                  = "sysadmin"
  administrator_login_password         = random_password.admin_password.result
  minimum_tls_version                  = var.minimum_tls_version
  public_network_access_enabled        = false
  outbound_network_restriction_enabled = false
  connection_policy                    = var.connection_policy
  tags                                 = merge(var.tags, local.common_tags)
  azuread_administrator {
    login_username              = local.login_username
    object_id                   = data.azuread_group.this.object_id
    azuread_authentication_only = true
  }
  # Managed Identity Configuration either SystemAssigned or UserAssigned
  dynamic "identity" {
    for_each = var.byok == true ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = [azurerm_user_assigned_identity.this[0].id]
    }
  }
  primary_user_assigned_identity_id            = var.byok == true ? azurerm_user_assigned_identity.this[0].id : null
  transparent_data_encryption_key_vault_key_id = var.byok == true ? module.core-byok[0].azure_key_ids[local.cmk_id_local] : null
  depends_on                                   = [azurerm_resource_group.this, module.core-byok, time_sleep.wait_for_the_membership]
}

resource "azurerm_user_assigned_identity" "this" {
  count               = var.byok == true ? 1 : 0
  location            = var.location
  name                = "uaid-${local.sqlserver_name}"
  resource_group_name = local.resource_group_name
  tags                = merge(var.tags, local.common_tags)
  depends_on          = [azurerm_resource_group.this]
}

data "azurerm_user_assigned_identity" "secondary_byok" {
  provider            = azurerm.byok_secondary
  count               = var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)
  name                = "uaid-${data.azurerm_mssql_server.byok_secondary_servers[count.index].name}"
  resource_group_name = data.azurerm_mssql_server.byok_secondary_servers[count.index].resource_group_name
}
##################################
#  Time sleep
###################################
resource "time_sleep" "this" {
  create_duration = "50s"

  depends_on = [
    azurerm_mssql_server.this
  ]
}

#Delay  creation to allow AD Group membership for Key Vault Access Policies
resource "time_sleep" "wait_for_the_membership" {
  count           = var.byok == true ? 1 : 0
  create_duration = "120s"
  depends_on      = [azurerm_user_assigned_identity.this, module.core-byok]
}

##############################################
# Adding Active Directory group to SQL Server
###############################################
data "azuread_group" "this" {
  display_name = local.login_username
}

##################################################
# vnet Details
##################################################
data "azurerm_resources" "pep_vnet" {
  type                = "Microsoft.Network/virtualNetworks"
  name                = var.pep_vnet
  resource_group_name = var.pep_vnet_rg
}

##################################################
# subnet Details
##################################################
data "azurerm_subnet" "this" {
  name                 = var.pep_subnet
  resource_group_name  = var.pep_vnet_rg
  virtual_network_name = var.pep_vnet
}

################################################
# private end point for Sql Server
################################################
resource "azurerm_private_endpoint" "this" {
  depends_on          = [azurerm_mssql_server.this]
  name                = format("%s-%s", local.sqlserver_name, "pep")
  location            = var.location
  resource_group_name = local.resource_group_name
  subnet_id           = data.azurerm_subnet.this.id
  tags                = merge(var.tags, local.common_tags)
  private_service_connection {
    name                           = format("%s-%s", local.sqlserver_name, "pep")
    private_connection_resource_id = azurerm_mssql_server.this.id
    is_manual_connection           = false
    subresource_names              = ["sqlServer"]
  }
}

##############################################
#  Audting enabled for SQL Server 
###############################################
resource "azurerm_mssql_server_extended_auditing_policy" "this" {
  server_id              = azurerm_mssql_server.this.id
  log_monitoring_enabled = true
  depends_on             = [azurerm_mssql_server.this]
}

#####################################################
# Audting log analytics enabled for SQL Server 
#####################################################
resource "azurerm_monitor_diagnostic_setting" "this" {
  name                       = local.diagnostic_settings_name
  target_resource_id         = "${azurerm_mssql_server.this.id}/databases/master"
  log_analytics_workspace_id = local.log_analytics_id
  enabled_log {
    category = "SQLSecurityAuditEvents"
  }
  depends_on = [time_sleep.this]
}

# ###################################################
# data block for secondary server information
data "azurerm_mssql_server" "failover_secondary" {
  count               = var.failover_groups == null ? 0 : length(var.failover_groups)
  name                = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, local.secondary_location, var.malcode, var.failover_groups[count.index].secondary_server_index)
  resource_group_name = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, local.secondary_location, var.malcode, var.failover_groups[count.index].secondary_server_index)
  depends_on          = [azurerm_mssql_server.this]
}

# Data block to get server information
data "azurerm_mssql_server" "this" {
  name                = format("%s-%s-sql-%s-%s", data.azurerm_subscription.current.display_name, var.location, var.malcode, var.sqlserver_index)
  resource_group_name = local.resource_group_name
  depends_on          = [azurerm_mssql_server.this]
}

# create block for failover group
resource "azurerm_mssql_failover_group" "fg" {
  count     = var.failover_groups == null ? 0 : length(var.failover_groups)
  name      = format("%s-%s-%s-%s-%s", data.azurerm_subscription.current.display_name, var.malcode, var.appname, var.failover_groups[count.index].failover_group_name, "fg")
  server_id = azurerm_mssql_server.this.id
  databases = formatlist("%s/databases/%s", azurerm_mssql_server.this.id, var.failover_groups[count.index].databases)
  tags      = merge(var.tags, local.common_tags)
  partner_server {
    id = data.azurerm_mssql_server.failover_secondary[count.index].id
  }
  read_write_endpoint_failover_policy {
    mode          = var.failover_groups[count.index].read_write_endpoint_failover_policy
    grace_minutes = var.failover_groups[count.index].grace_period
  }
}

# ###################################################
# add tags to failover group databases using azapi
# ###################################################

resource "time_sleep" "wait_for_failover_dbs" {
  count           = var.failover_groups == null? 0: 1
  create_duration = format("%dm", 5*length(local.dbs_to_tag)) # 5 mins per database sleep
  depends_on      = [azurerm_mssql_failover_group.fg]
}

resource "azapi_resource_action" "add_tags_to_fg_databases" {
  count       = length(local.dbs_to_tag)
  type        = "Microsoft.Sql/servers/databases@2023-05-01-preview"
  method      = "PATCH"
  resource_id = local.dbs_to_tag[count.index]
  #action      = "update"
  body = {
    tags = merge(var.tags, local.common_tags)
  }
  depends_on = [azurerm_mssql_failover_group.fg, time_sleep.wait_for_failover_dbs]
}




########################################
## BYOK Module
########################################
module "core-byok" {
  count        = var.byok == true ? 1 : 0
  source       = "localterraform.com/TD_PRIV_MOD_REG_ORG/core-byok/azurerm//modules/core-byok"
  version      = ">=2.0.0, < 3.0.0"
  malcode      = var.malcode
  env          = var.env
  subscription = data.azurerm_subscription.current.display_name
  location     = var.location
  appname      = var.appname
  instance_id  = local.sqlserver_name
  byok_index   = var.byok_index
  service_name = local.service_name
  consumers    = concat(local.default_consumer, local.secondary_server_consumers, local.secondary_server_consumers1)
}

##############################
# IAM Module for SQL Server
################################
data "external" "azure_imds_info" {
  program = ["python3", "${path.module}/../../scripts/get_vault_token.py"]
  query = {
    resource  = local.hcv_auth_resource
    client_id = local.terraform_client_ids[var.env]
  }
}

# Get the BYOK keys from primary server
data "azapi_resource_action" "get_this_azurekey" {
  type                   = "Microsoft.Sql/servers@2023-05-01-preview"
  method                 = "GET"
  resource_id            = azurerm_mssql_server.this.id
  action                 = "Keys"
  response_export_values = ["*"]
}

# Copy byok keys to secondary servers
resource "azapi_resource_action" "update_azurekey" {
  count        = var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)
  type        = "Microsoft.Sql/servers@2023-05-01-preview"
  method      = "PUT"
  resource_id = data.azurerm_mssql_server.byok_secondary_servers[count.index].id
  action      = format("Keys/%s", data.azapi_resource_action.get_this_azurekey.output.value.0.name)
  body = {
    properties = {
      serverKeyType = "AzureKeyVault"
      uri           = data.azapi_resource_action.get_this_azurekey.output.value.0.properties.uri
    }
  }
  depends_on = [data.azapi_resource_action.get_this_azurekey,azurerm_mssql_server.this]
}