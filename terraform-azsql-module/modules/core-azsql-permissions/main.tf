# - 
# - AZSQL Server and DB Permissions
# - This module configures permissions on the master db (or checks that it is configured) and also the current database based on the permissions input
# - 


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
  
  ide_dba_groups = [for dl in var.dba_lob:
      {
        logical_name  = format("ide-dba-%s",dl)
        roles = [
          "asql-base-dba"
        ]
      }
  ]

  azsql_managed_permissions = {
    user_access = local.ide_dba_groups
  }

  hcv_auth_role      = "azcld-terraform"
  hcv_auth_resource  = "https://management.azure.com/"
  terraform_location = data.external.azure_imds_info.result.location
  hcv_url            = "https://vault-${substr(local.terraform_location, 0, 1)}.${var.env}.azure.td.com"

  iam_control_branch = "main"
  iam_service_name = "asql"
  iam_instance_id = format("%s-%s",local.sqlserver_name, var.databasename)
}


provider "azurerm" {
  features {}
  alias           = "management"
  subscription_id = local.management_subscription_id
}

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}


data "azurerm_mssql_server" "this" {
  name                = local.sqlserver_name
  resource_group_name = var.sql_server_resource_group
  depends_on = [ var.db_deploy_done ]
}

data "azurerm_mssql_database" "this" {
  server_id = data.azurerm_mssql_server.this.id
  name = format("%s-%s", var.appname, var.databasename)
  depends_on = [ var.db_deploy_done ]
}

data "external" "azure_imds_info" {
  program = ["python3", "${path.module}/../../scripts/get_vault_token.py"]
  query = {
    resource  = local.hcv_auth_resource
    client_id = local.terraform_client_ids[var.env]
  }
}

provider "vault" {
  address = local.hcv_url
  auth_login {
    path = "auth/azure/login"
    parameters = {
      role                = local.hcv_auth_role
      jwt                 = data.external.azure_imds_info.result.access_token
      subscription_id     = data.external.azure_imds_info.result.subscription_id
      resource_group_name = data.external.azure_imds_info.result.resource_group_name
      vm_name             = data.external.azure_imds_info.result.vm_name
    }
  }
}

module "core_iam_user_access" {
  count            = var.permissions == null ? 0 : 1
  source           = "localterraform.com/TD_PRIV_MOD_REG_ORG/core-iam/azurerm//modules/core-iam-user-access"
  version          = ">= 1.0.3, < 2.0.0"
  malcode          = var.malcode
  appname          = var.appname
  service_name     = local.iam_service_name
  env              = var.env
  instance_id      = local.iam_instance_id
  assignment_scope = data.azurerm_mssql_database.this.id
  user_access      = var.permissions.user_access
  control_branch   = local.iam_control_branch
}

module "core_iam_service_provider" {
  count            = var.permissions == null ? 0 : 1
  source           = "localterraform.com/TD_PRIV_MOD_REG_ORG/core-iam/azurerm//modules/core-iam-service-provider"
  version          = ">= 1.0.3, < 2.0.0"
  malcode          = var.malcode
  appname          = var.appname
  service_name     = local.iam_service_name
  env              = var.env
  instance_id      = local.iam_instance_id
  assignment_scope = data.azurerm_mssql_database.this.id
  service_access   = var.permissions.service_access
  control_branch   = local.iam_control_branch
}

# calling managed group access gives us all the required groups as well automatically
module "core_iam_managed_group_access" {
  source           = "localterraform.com/TD_PRIV_MOD_REG_ORG/core-iam-mgd-group-access/azure//modules/core-iam-mgd-group-access"
  version          = ">= 0.0.1, < 0.2.0"

  permissions      = local.azsql_managed_permissions
  service_name     = local.iam_service_name
  malcode          = var.malcode
  appname          = var.appname
  instance_id      = local.iam_instance_id
  assignment_scope = data.azurerm_mssql_database.this.id
  env              = lower(var.env)
  control_branch   = local.iam_control_branch
}

resource "null_resource" "always_run" {
  triggers = {
    timestamp = "${timestamp()}"
  }
  depends_on = [ data.azurerm_mssql_database.this ]
}

resource "null_resource" "sql_roles_permissions" {
  provisioner "local-exec" {
    command = "python3 ${path.module}/../../scripts/sql_roles_permissions.py"
    environment = {
      user_group_permissions           = self.triggers.user_group_permissions
      service_group_permissions        = self.triggers.service_group_permissions
      managed_groups_role_assignments  = self.triggers.managed_groups_role_assignments
      required_groups_role_assignments = self.triggers.required_groups_role_assignments
      server_name                      = self.triggers.server_name
      db_name                          = self.triggers.db_name
      terraform_client_id              = self.triggers.terraform_client_id
      roles_mapping_file               = "${path.module}/../../scripts/role_mapping.yml"
      server_roles_mapping_file        = "${path.module}/../../scripts/server_role_mapping.yml"
      environment                      = self.triggers.environment
      schemas                          = self.triggers.schemas
      malcode                          = self.triggers.malcode
    }
  }
  triggers = {
    user_group_permissions           = jsonencode(try(module.core_iam_user_access.0.user_access_output, []))
    service_group_permissions        = jsonencode(try(module.core_iam_service_provider.0.service_access_output, []))
    managed_groups_role_assignments  = jsonencode(module.core_iam_managed_group_access.managed_groups_role_assignments)
    required_groups_role_assignments = jsonencode(module.core_iam_managed_group_access.required_groups_role_assignments)
    server_name                      = data.azurerm_mssql_server.this.fully_qualified_domain_name
    db_name                          = data.azurerm_mssql_database.this.name
    terraform_client_id              = local.terraform_client_ids[var.env]
    environment                      = var.env
    schemas                          = jsonencode(var.schemas)
    malcode                          = var.malcode
  }
  lifecycle {
    replace_triggered_by = [
      null_resource.always_run
    ]
  }

  depends_on = [module.core_iam_service_provider, module.core_iam_user_access, module.core_iam_managed_group_access]
}