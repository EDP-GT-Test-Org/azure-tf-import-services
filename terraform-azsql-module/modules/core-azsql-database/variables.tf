# - 
# - azsql Service - LOB Module Variables for database
# - 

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
variable "costcenter" {
  type        = string
  description = "This is the costcenter identifier."
}
variable "dataclassification" {
  type        = string
  description = "This will be a tag which, specifies the dataclassification associated with the AZSQL."
  default     = "Internal"
}
variable "zone" {
  type        = string
  description = "Zone information"
  default     = "zone3"
}
variable "networkzone" {
  type        = string
  description = "provide networksubzone for AZSQL"
  default     = "zone3"
}
variable "networksubzone" {
  type        = string
  description = "provide networksubzone for AZSQL"
  default     = "general"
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
variable "commit" {
  type        = string
  description = "This will be a tag which, specifies the commit hash for the AZSQL deployment."
  default     = ""
}
variable "userid" {
  type        = string
  description = "This will be a tag which, specifies the ID of the individual who deployed the AZSQL."
}

variable "sqlserver_index" {
  type        = string
  description = "This is the Server Server name"
}
variable "databasename" {
  type        = string
  description = "This is the name of the database"
}

variable "location" {
  type        = string
  description = "This is the location of the database"
}

variable "env" {
  description = "Name of the environment"
  type        = string
}
variable "collation" {
  type        = string
  description = "Specify the collation of the database"
}

variable "max_size_gb" {
  type        = number
  description = "Specify database size"
  default     = -1
}

variable "sku_name" {
  type        = string
  description = "Specify the SKU of the database"
  validation {
    condition = contains(["S0", "S1", "S2", "S3", "S4", "S6", "S7", "S9", "S12", "P1", "P2", "P4", "P6", "P11", "P15", "HS_Gen5_2",
      "HS_PRMS_2", "HS_MOPRMS_2", "HS_Gen5_4", "HS_PRMS_4", "HS_MOPRMS_4", "HS_Gen5_6",
      "HS_PRMS_6", "HS_MOPRMS_6", "HS_Gen5_8", "HS_PRMS_8", "HS_MOPRMS_8", "HS_Gen5_10", "HS_PRMS_10",
      "HS_MOPRMS_10", "HS_Gen5_12", "HS_PRMS_12", "HS_MOPRMS_12", "HS_Gen5_14", "HS_PRMS_14", "HS_MOPRMS_14",
      "HS_Gen5_16", "HS_PRMS_16", "HS_MOPRMS_16", "HS_Gen5_18", "HS_PRMS_18", "HS_MOPRMS_18", "HS_Gen5_20",
      "HS_PRMS_20", "HS_MOPRMS_20", "HS_Gen5_24", "HS_PRMS_24", "HS_MOPRMS_24", "HS_Gen5_32",
      "HS_PRMS_32", "HS_MOPRMS_32", "HS_Gen5_40", "HS_PRMS_40", "HS_MOPRMS_40", "HS_Gen5_80", "HS_PRMS_80",
    "HS_MOPRMS_80", "HS_PRMS_128"], title(var.sku_name))
    error_message = <<EOT
                      "The sku_name value must be one of ["S0", "S1", "S2", "S3", "S4", "S6", "S7", "S9", "S12", "P1", "P2", "P4", "P6", "P11", "P15", "HS_Gen5_2",
                       "HS_PRMS_2", "HS_MOPRMS_2", "HS_Gen5_4", "HS_PRMS_4", "HS_MOPRMS_4", "HS_Gen5_6", 
                       "HS_PRMS_6", "HS_MOPRMS_6", "HS_Gen5_8", "HS_PRMS_8", "HS_MOPRMS_8", "HS_Gen5_10", "HS_PRMS_10", 
                       "HS_MOPRMS_10", "HS_Gen5_12", "HS_PRMS_12", "HS_MOPRMS_12", "HS_Gen5_14", "HS_PRMS_14", "HS_MOPRMS_14",
                       "HS_Gen5_16", "HS_PRMS_16", "HS_MOPRMS_16", "HS_Gen5_18", "HS_PRMS_18", "HS_MOPRMS_18", "HS_Gen5_20",
                       "HS_PRMS_20", "HS_MOPRMS_20", "HS_Gen5_24", "HS_PRMS_24", "HS_MOPRMS_24", "HS_Gen5_32",
                       "HS_PRMS_32", "HS_MOPRMS_32", "HS_Gen5_40", "HS_PRMS_40", "HS_MOPRMS_40", "HS_Gen5_80", "HS_PRMS_80", 
                       "HS_MOPRMS_80", "HS_PRMS_128"]."
                    EOT
  }
}

variable "zone_redundant" {
  type        = bool
  description = "Zone redundent for database"

}

# Restore database point in time
variable "restore_point_in_time" {
  description = "Restore database point in time"
  type = object({
    point_in_time_restore = string
    source_database_name  = string
  })
  default = null
}

# Recover database from another region
variable "recover_database" {
  description = "Recover database from another region and another logical server."
  type = object({
    database_to_restore    = string
    sqlserver_name_restore = string
    resource_group_name_restore = string

  })
  default = null
}

variable "restore_database" {
  description = "Restore database from deleted databases."
  type = object({
    deleted_database              = string
    sqlserver_name_deletedatabase = string
    resource_group_name_deleted_database = string

  })
  default = null
}
variable "copy_database" {
  description = "Copy database from another region and another logical server."
  type = object({
    database_to_copy    = string
    sqlserver_name_copy = string
    resource_group_name_copy = string
    subscription_id     = string
  })
  default = null

}

variable "tags" {
  type        = map(string)
  description = "define database tags"
  default = {
  }
}

# geo replication variable
variable "geo_replication" {
  description = "Geo replication for database"
  type = object({
    source_sqlserver_index = string
    source_location        = string
    source_resource_group_name = string
  })
  default = null
}

variable "enable_diagnostics" {
  type        = bool
  description = "enable database diagnostics"
  default     = true
}

# This should now be a required variable
variable "sql_server_resource_group" {
  description = "The name of the resource group."
  type        = string
}