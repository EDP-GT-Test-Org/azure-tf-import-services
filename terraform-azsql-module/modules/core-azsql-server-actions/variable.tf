variable "sqlserver_index" {
  type        = number
  description = "This will be a index which, specifies the server name for the AZSQL deployment."
}

variable "env" {
  type        = string
  description = "This is the LOB identifier."
}

variable "malcode" {
  type        = string
  description = "This is the malcode identifier."
}
variable "location" {
  type = string
}
variable "failover" {
  type = object({
    failover_group_name = string
    force               = bool
  })
  description = "parameters for force failover"
  default     = null
}

variable "delete_replicadatabase" {
  type        = string
  description = "delete replica database from the failover group"
  default     = null
}

variable "sql_server_resource_group" {
  description = "The name of the resource group."
  type        = string
  default     = null
}