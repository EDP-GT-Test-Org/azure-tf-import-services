# - 
# - azsql Service - LOB Module Variables
# - 

variable "sqlserver_index" {
  type        = string
  description = "This is the Server Server index used in previous deployment"
}

variable "databasename" {
  type        = string
  description = "This is the name of the database to deploy. Cannot be master"
  validation {
    condition     = var.databasename != "master"
    error_message = "database name cannot be master"
  }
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

variable "dba_lob" {
  type        = list(string)
  description = "DBA LOB code to configure for database"
  validation {
    condition     = length([for dl in var.dba_lob : true if contains(["tdct", "amcb", "wm", "tds", "ets", "ep", "tdi", "dc"], dl)]) == length(var.dba_lob)
    error_message = "All dba_lob values must be in [tdct, amcb, wm, tds, ets, ep, tdi, dc]"
  }
}

variable "permissions" {
  type = object({
    exception_branch = optional(string, "main")
    user_access = optional(list(object({
      logical_name  = string
      support_level = string
      roles         = list(string)
      custom_access = optional(object({
        roles = optional(list(string))
        permissions = optional(list(object({
          permission = string
          securables = optional(list(string))
          objects    = optional(list(string))
        })))
      }))
    })))
    service_access = optional(map(object({
      consumer_malcode = optional(string)
      consumer_appname = optional(string)
      roles            = list(string)
      custom_access = optional(object({
        roles = optional(list(string))
        permissions = optional(list(object({
          permission = string
          securables = optional(list(string))
          objects    = optional(list(string))
        })))
      }))
    })))
  })
  validation {
    condition     = var.permissions == null ? true : var.permissions.user_access == null ? true : alltrue([for k, v in var.permissions.user_access : can(regex("^[a-zA-Z][a-zA-Z\\-0-9]{1,63}$", v.logical_name))])
    error_message = "A logical name provided in the user_access map is formatted incorrectly.  Logical names can only be formatted with upper case latters, lower case letters, numbers, and hyphens."
  }
  validation {
    condition     = var.permissions == null ? true : var.permissions.user_access == null ? true : alltrue([for k, v in var.permissions.user_access : contains(["common", "appname", "malcode"], v.support_level)])
    error_message = "support_level must be one of the following values ['common','malcode','appname']"
  }
  validation {
    condition     = var.permissions == null ? true : var.permissions.service_access == null ? true : alltrue([for k, v in var.permissions.service_access : can(regex("^[a-zA-Z][a-zA-Z\\-0-9]{1,63}$", k))])
    error_message = "A logical name provided in the service_access map is formatted incorrectly.  Logical names can only be formatted with upper case latters, lower case letters, numbers, and hyphens."
  }
  validation {
    condition     = var.permissions == null ? true : var.permissions.service_access == null ? true : alltrue([for k, v in var.permissions.service_access : v.consumer_malcode != null && v.consumer_appname != null ? true : v.consumer_malcode == null && v.consumer_appname == null ? true : v.consumer_malcode != null && v.consumer_appname == null ? true : false])
    error_message = "The consumer_appname and consumer_malcode are optional. However you cannot have consumer_appname without consumer_malcode"
  }
}

variable "schemas" {
  type        = list(string)
  description = "Schemas to add to the database"
  default     = []
}

variable "db_deploy_done" {
  type = string
  description = "Hook to link to completed deployment of databases"
  default = "done"
  
}

variable "sql_server_resource_group" {
  description = "The name of the resource group."
  type        = string
}