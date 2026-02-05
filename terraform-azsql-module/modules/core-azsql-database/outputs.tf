
output "sql_databasename" {
  value = azurerm_mssql_database.this.name
}
output "sql_database_id" {
  value = azurerm_mssql_database.this.id
}

output "deploy_completed" {
  value = null_resource.always_run_at_end.id
}

