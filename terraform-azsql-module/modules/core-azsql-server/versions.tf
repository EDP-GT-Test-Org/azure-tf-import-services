terraform {
  backend "remote" {}
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = ">= 2.42.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = ">= 2.0.0"
    }
    ciphertrust = {
      source  = "ciphert/ciphertrust"
      version = "0.10.4-beta"
    }
    vault = {
      source  = "hashicorp/vault"
      version = ">=2.18.0"
    }

  }
  required_version = ">= 1.3.0"
}

###################
# Byok specifics
###################
locals {

  token_url   = "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fmanagement.azure.com%2F&client_id=${data.azuread_client_config.terraform_client.client_id}"
  compute_url = "http://169.254.169.254/metadata/instance/compute?api-version=2021-02-01"
  vault_addr  = "https://vault-${substr(data.external.vm_imds.result["location"], 0, 1)}.${var.env}.azure.td.com"

  cckm_vault_access_path = "azcld/csl/"

  cckm_englab_url = "https://ctm.dev-td.com"
  cckm_dev_url    = "https://ctm.dev-td.com"
  cckm_pat_url    = "https://ctm.pat-td.com"
  cckm_prod_url   = "https://ctm.td.com/"


  cckm_url = {
    "englab" = local.cckm_englab_url
    "dev"    = local.cckm_dev_url
    "qa"     = local.cckm_englab_url
    "pat"    = local.cckm_pat_url
    "prod"   = local.cckm_prod_url
  }[var.env]

}


data "azuread_client_config" "terraform_client" {} # Get Terraform runner ID

data "external" "vm_imds" {
  program = ["sh", "-c", <<-EOT
      token=$(curl '${local.token_url}' -H "Metadata: true" -s | jq -r .access_token)
      location=$(curl '${local.compute_url}' -H "Metadata: true" -s | jq -r '.location')
      echo '{"token":"'$token'","location":"'$location'"}'
    EOT
  ]
}



provider "vault" {
  max_retries     = 20  # Default is 2 but this avoids intermittent HTTP 500 errors
  max_retries_ccc = 100 # Default is 10 but this avoids intermittent HTTP 412 errors
  address         = local.vault_addr
  auth_login {
    path = "auth/azure/login"
    parameters = {
      role = "azcld-terraform"
      jwt  = data.external.vm_imds.result["token"]
    }
  }
}


# ##### Fetch keys for CCKM access from HCV ######

data "vault_generic_secret" "cckm_appuser" {
  path = "azcld/csl//cckmAppUser"

}


data "vault_generic_secret" "cckm_secret" {
  path = "azcld/csl//cckmAppSecret"

}


# ##### Ciphertrust Connection ########


provider "ciphertrust" {

  address     = local.cckm_url
  username    = data.vault_generic_secret.cckm_appuser.data["main"]
  password    = data.vault_generic_secret.cckm_secret.data["main"]
  auth_domain = "CCKM"

}