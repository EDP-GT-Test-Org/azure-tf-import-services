Terraform Documentation for MSSQL Database 

https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/mssql_database

azurerm_mssql_database:

Below parametes are required to create database:

name  - Name of the database 
server_id - SQL Server id  
collation  - Type of collation
max_size_gb - Size of the database if we skip this value it will pick max size based on SKU
sku_name  - SKU for the Database
tags - Tags for the database

#Below paramters are required when we need to restore database 
create_mode - 
Default: regular database creation.

Copy: creates a database as a copy of an existing database. sourceDatabaseId must be specified as the resource ID of the source database.

Secondary: creates a database as a secondary replica of an existing database. sourceDatabaseId must be specified as the resource ID of the existing primary database.

PointInTimeRestore: Creates a database by restoring a point in time backup of an existing database. sourceDatabaseId must be specified as the resource ID of the existing database, and restorePointInTime must be specified.
# Data restore from Same region
# create_mode = "PointInTimeRestore" # "PointInTimeRestore"
# creation_source_database_id = ""
# restore_point_in_time = "2024-02-03T19:10:00Z"

Recovery: Creates a database by restoring a geo-replicated backup. sourceDatabaseId must be specified as the recoverable database resource ID to restore.
# Restore from different region
# create_mode = "Recovery" 
# recover_database_id = ""

Restore: Creates a database by restoring a backup of a deleted database. sourceDatabaseId must be specified. If sourceDatabaseId is the database's original resource ID, then sourceDatabaseDeletionDate must be specified. Otherwise sourceDatabaseId must be the restorable dropped database resource ID and sourceDatabaseDeletionDate is ignored. restorePointInTime may also be specified to restore from an earlier point in time.

RestoreLongTermRetentionBackup: Creates a database by restoring from a long term retention vault. recoveryServicesRecoveryPointResourceId must be specified as the recovery point resource ID.

restore_point_in_time - This time is utc
creation_source_database_id  - Id for the database to be restored.
