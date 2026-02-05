# - 
# - azsql Service - LOB Module Variables
# - 

variable "sqlserver_index" {
  type        = number
  description = "This will be a index which, specifies the server name for the AZSQL deployment."
}
variable "sql_version" {
  type        = string
  description = "Version of SQL Server to be deployed"
  default     = "12.0"
}

variable "initialize_sql_script_execution" {
  description = "Allow/deny to create and initialize Sql Server Data"
  default     = false
}
variable "sqldb_init_script_file" {
  description = "SQL Script file name to create database"
  default     = "../artifacts/schema.sql"
}
variable "env" {
  type        = string
  description = "This is the LOB identifier."
}
variable "lob" {
  type        = string
  description = "This is the LOB identifier."
}

variable "malcode" {
  type        = string
  description = "This is the malcode identifier."
}
variable "appname" {
  type        = string
  description = "This is the malcode identifier."
}
variable "location" {
  type = string
}

variable "costcenter" {
  type        = string
  description = "This is the costcenter identifier."
}

variable "dataclassification" {
  type        = string
  description = "This will be a tag which, specifies the dataclassification associated with the AZSQL."
  default     = "Internal"
}

variable "pep_vnet" {
  type        = string
  description = "This is vnet for  private end point"
}
variable "pep_subnet" {
  type        = string
  description = "This will be a  specifies the network zone the AZSQL resides in."
}

variable "pep_vnet_rg" {
  type        = string
  description = "This will be a  resource group of vnet residing"
  default     = ""
}

variable "networkzone" {
  type        = string
  description = "provide networkzone for AZSQL"
  default     = "zone3"
}
variable "networksubzone" {
  type        = string
  description = "provide networksubzone for AZSQL"
  default     = "general"
}

variable "projectid" {
  type        = string
  description = "This will be a tag which, specifies the Clarity or IT Number for the project to be billed."
}

variable "userid" {
  type        = string
  description = "This will be a tag which, specifies the ID of the individual who deployed the AZSQL."
}

variable "drriskrating" {
  type        = string
  description = "This will be a tag which, specifies the required DR risk rating of the AZSQL."
  default     = "Moderate" # One of ["Extensive", "Major", "Moderate", "Minor", "Insignificant"]
}

variable "availability" {
  type        = string
  description = "This will be a tag which, specifies the required availability of the AZSQL."
  default     = "Moderate" # One of ["Extensive", "Major", "Moderate", "Minor", "Insignificant"]
}
variable "commit" {
  type        = string
  description = "This will be a tag which, specifies the commit hash for the AZSQL deployment."
  default     = ""
}

variable "confidentiality" {
  type        = string
  description = "This will be a tag which, specifies the commit hash for the AZSQL deployment."
  default     = "NotAssessed" # One of ["Very High","VeryHigh","High","Medium","Low","Not Assessed","NotAssessed","Extensive","Major","Moderate","Insignificant"]
}

variable "integrity" {
  type        = string
  description = "This will be a tag for integrity."
}
variable "dcj" {
  type        = string
  description = "This will be a tag for dcj."
}

variable "tforganization" {
  type        = string
  description = "This will be a tag which, specifies the Terraform orginization for the AZSQL deployment."
}

variable "tfworkspace" {
  type        = string
  description = "This will be a tag which, specifies the Terraform workspace for the AZSQL deployment."
}

variable "platformdeployedfrom" {
  type        = string
  description = "This is the platformdeployedfrom identifier."
}

variable "zone" {
  type        = string
  description = "Zone information"
  default     = "zone3"
}
variable "connection_policy" {
  description = "Client connection policy for SQL Server."
  type        = string
  default     = "Default"
}
variable "minimum_tls_version" {
  description = "TLS version supported for SQL Server"
  type        = string
  default     = "1.2"
}

# AZSQL tags
variable "tags" {
  type        = map(string)
  description = "define AZSQL  tags"
}

# failover group variables
# AZSQL Server configurations for failover
variable "failover_groups" {
  description = "Failover group configurations"
  type = list(object({
    secondary_server_index              = string
    failover_group_name                 = string
    read_write_endpoint_failover_policy = string
    grace_period                        = optional(number)
    databases                           = optional(list(string))
  }))
  default = null
}

variable "byok" {
  type        = bool
  description = "If SqlServer using Customer Managed Key"
  default     = false
}

# variable for copy_byok_key server information as list
variable "byok_secondary_servers" {
  type = list(object({
    server_index      = number
    subscription_name = string
    location          = string
  }))
  default = null
}

variable "byok_index" {
  type        = number
  description = "This will be a index which, specifies the server name for the AZSQL deployment."
  default     = 1
}

variable "existing_resource_group" {
  description = "The name of the resource group. If not provided, a new resource group will be created"
  type        = string
  default     = null
}