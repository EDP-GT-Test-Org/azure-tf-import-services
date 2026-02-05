# Azsql Server and Database lock  - Terraform Module

This lob module allows you to create Locks for Azure SQL Server and database  resources. The deployment includes the following main Azure resources:


## Prerequisites

The following resources are required to be deployed prior to any azsql server and database  deployment:


## Enterprise variable parameters

This module accepts enterprise variable parameters shown in the following example: 

```hcl
subscription            = "e4001"
lob                     = "englab"
malcode                 = "tdai"
region                  = "centralus"
database_names          = ["demotest"]
```
## Deploying examples
Please refer to the GitHub Example directory.
