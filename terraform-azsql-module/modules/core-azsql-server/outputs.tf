output "sqlserver_id" {
  value       = azurerm_mssql_server.this.id
  description = "SQL Server id"
}

output "sqlserver_name" {
  value       = azurerm_mssql_server.this.name
  description = "SQL Server name"
}

output "sql_server_resource_group" {
  value = azurerm_mssql_server.this.resource_group_name
}

output "resource_group_location" {
  value = azurerm_mssql_server.this.location
}

output "sqlserver_fqdn" {

  value = azurerm_mssql_server.this.fully_qualified_domain_name
}

output "sql_private_endpoint" {

  value = azurerm_private_endpoint.this.name
}

output "zone" {
  value = azurerm_mssql_server.this.tags.zone

}

output "consumers" {
  value = concat(local.default_consumer, local.secondary_server_consumers, local.secondary_server_consumers1)

}


output "azure_key_ids" {
  value       = var.byok ? module.core-byok[0].azure_key_ids : null
  description = "The resource ID for the Key"

}

output "byok_secondary_servers" {
  value = var.byok_secondary_servers != null ? var.byok_secondary_servers : null
}
output "secondary_uri" {
  value = var.byok_secondary_servers != null ? data.azapi_resource_action.get_this_azurekey.output.value : null

}

output "tde" {
  value = data.azurerm_mssql_server.this.transparent_data_encryption_key_vault_key_id
}
