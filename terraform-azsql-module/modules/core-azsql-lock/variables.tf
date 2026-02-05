# - 
# - postgreSQL Lock - LOB Module Variables
# - 
variable "malcode" {
  type        = string
  description = "This is the malcode identifier."
  default     = ""
}

variable "location" {
  type        = string
  description = "This is the Azure region identifier."
  default     = ""
}

variable "sql_server_name" {
  type        = string
  description = "This is the sql server name"
  default     = ""
}

variable "sql_resource_group_name" {
  type        = string
  description = "This is the azsql server resource group name"
  default     = ""
}

variable "database_names" {
  type        = list(string)
  description = "This will be the array of azsql database names."
  default     = null
}