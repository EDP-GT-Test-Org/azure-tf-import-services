# Terraform Import Sequence: Azure SQL Server with Failover Group + BYOK

This document describes the correct step-by-step Terraform import sequence for an Azure SQL
Server deployment that has **both Failover Group and BYOK (Customer-Managed Key) enabled**,
where the primary and secondary servers share the same key copied from the primary to the
secondary via `azapi_resource_action.update_azurekey`.

---

## Why the Sequence Matters

The `core-azsql-server` module creates resources in the following dependency order at apply
time. Terraform must find all prior resources in state before it can reconcile a resource
that references them. Importing out of order causes plan diffs or errors.

```
# Resources shown below belong to the core-azsql-server module (used for both
# the primary and secondary server workspaces). In import blocks, the root
# module address is the wrapper module name in your composition, e.g.
# module.<primary_server_module> or module.<secondary_server_module>.

azurerm_user_assigned_identity.this[0]     (byok == true)
  └─► module.core-byok[0]
        └─► time_sleep.wait_for_the_membership[0]  (120 s)
              └─► azurerm_mssql_server.this
                    ├─► time_sleep.this  (50 s)
                    │     └─► azurerm_monitor_diagnostic_setting.this
                    ├─► azurerm_private_endpoint.this
                    ├─► azurerm_mssql_server_extended_auditing_policy.this
                    ├─► data.azapi_resource_action.get_this_azurekey  (reads key from primary)
                    │     └─► azapi_resource_action.update_azurekey[*]  (copies key to secondary)
                    └─► data.azurerm_mssql_server.failover_secondary[*]
                          └─► azurerm_mssql_failover_group.fg[*]
                                └─► time_sleep.wait_for_failover_dbs[0]
                                      └─► azapi_resource_action.add_tags_to_fg_databases[*]
```

---

## Resource Reference: `core-azsql-server/main.tf`

### All Resource Blocks and `depends_on` Chains

| Resource | `count` conditional | `depends_on` |
|---|---|---|
| `azurerm_resource_group.this` | `var.existing_resource_group == null ? 1 : 0` | _(none)_ |
| `azurerm_user_assigned_identity.this` | `var.byok == true ? 1 : 0` | `azurerm_resource_group.this` |
| `module.core-byok` | `var.byok == true ? 1 : 0` | implicit on `azurerm_user_assigned_identity.this` via `consumers` input |
| `time_sleep.wait_for_the_membership` | `var.byok == true ? 1 : 0` | `azurerm_user_assigned_identity.this`, `module.core-byok` |
| `azurerm_mssql_server.this` | always 1 | `azurerm_resource_group.this`, `module.core-byok`, `time_sleep.wait_for_the_membership` |
| `time_sleep.this` | always 1 | `azurerm_mssql_server.this` |
| `azurerm_private_endpoint.this` | always 1 | `azurerm_mssql_server.this` |
| `azurerm_mssql_server_extended_auditing_policy.this` | always 1 | `azurerm_mssql_server.this` |
| `azurerm_monitor_diagnostic_setting.this` | always 1 | `time_sleep.this` |
| `data.azurerm_mssql_server.failover_secondary` | `var.failover_groups == null ? 0 : length(var.failover_groups)` | `azurerm_mssql_server.this` |
| `azurerm_mssql_failover_group.fg` | `var.failover_groups == null ? 0 : length(var.failover_groups)` | `data.azurerm_mssql_server.failover_secondary[*]` |
| `time_sleep.wait_for_failover_dbs` | `var.failover_groups == null ? 0 : 1` | `azurerm_mssql_failover_group.fg` |
| `azapi_resource_action.add_tags_to_fg_databases` | `length(local.dbs_to_tag)` | `azurerm_mssql_failover_group.fg`, `time_sleep.wait_for_failover_dbs` |
| `data.azapi_resource_action.get_this_azurekey` | always (data source) | implicit on `azurerm_mssql_server.this` |
| `azapi_resource_action.update_azurekey` | `var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)` | `data.azapi_resource_action.get_this_azurekey`, `azurerm_mssql_server.this` |

### `byok_secondary_servers` BYOK Key-Copy Logic

```hcl
# Reads the BYOK key name and URI from the primary server
data "azapi_resource_action" "get_this_azurekey" {
  type                   = "Microsoft.Sql/servers@2023-05-01-preview"
  method                 = "GET"
  resource_id            = azurerm_mssql_server.this.id
  action                 = "Keys"
  response_export_values = ["*"]
}

# Copies the primary server's key to each secondary server listed in byok_secondary_servers
resource "azapi_resource_action" "update_azurekey" {
  count       = var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)
  type        = "Microsoft.Sql/servers@2023-05-01-preview"
  method      = "PUT"
  resource_id = data.azurerm_mssql_server.byok_secondary_servers[count.index].id
  action      = format("Keys/%s", data.azapi_resource_action.get_this_azurekey.output.value.0.name)
  body = {
    properties = {
      serverKeyType = "AzureKeyVault"
      uri           = data.azapi_resource_action.get_this_azurekey.output.value.0.properties.uri
    }
  }
  depends_on = [data.azapi_resource_action.get_this_azurekey, azurerm_mssql_server.this]
}
```

> **Important:** `azapi_resource_action` resources are **action-based** API calls — they are
> not state-tracked objects. **Do not include them in `import` blocks.** After the import of
> all other resources is complete and `terraform apply` runs, Terraform re-executes the PUT
> call. Because the key is already present on the secondary server, this is a **safe,
> idempotent operation** with no impact on replication.

### `azurerm_mssql_failover_group` Resource

```hcl
resource "azurerm_mssql_failover_group" "fg" {
  count     = var.failover_groups == null ? 0 : length(var.failover_groups)
  name      = format("%s-%s-%s-%s-%s",
                data.azurerm_subscription.current.display_name,
                var.malcode, var.appname,
                var.failover_groups[count.index].failover_group_name,
                "fg")
  server_id = azurerm_mssql_server.this.id
  databases = formatlist("%s/databases/%s",
                azurerm_mssql_server.this.id,
                var.failover_groups[count.index].databases)
  partner_server {
    id = data.azurerm_mssql_server.failover_secondary[count.index].id
  }
  read_write_endpoint_failover_policy {
    mode          = var.failover_groups[count.index].read_write_endpoint_failover_policy
    grace_minutes = var.failover_groups[count.index].grace_period
  }
}
```

The failover group name format is:
```
<subscription_display_name>-<malcode>-<appname>-<failover_group_name>-fg
```

---

## Resource Reference: `core-azsql-database/main.tf`

### `create_mode` Logic

The `create_mode` local is resolved by a nested ternary cascade (evaluated left-to-right):

```hcl
create_mode = var.restore_point_in_time == null
  ? (var.restore_database == null
    ? (var.recover_database == null
      ? (var.copy_database == null
        ? (var.geo_replication == null ? "Default" : "OnlineSecondary")
        : "Copy")
      : "Recovery")
    : "Restore")
  : "PointInTimeRestore"
```

| Scenario | `create_mode` value |
|---|---|
| Normal primary database | `"Default"` |
| Geo-replica (secondary) database | `"OnlineSecondary"` |
| Copy of existing database | `"Copy"` |
| Recovery from geo-redundant backup | `"Recovery"` |
| Restore from deleted database | `"Restore"` |
| Point-in-time restore | `"PointInTimeRestore"` |

> **Critical for import:** When `geo_replication` is set in `tfvars`, Terraform resolves
> `create_mode = "OnlineSecondary"`. If `geo_replication` is **not set** before importing a
> replica database, Terraform resolves `create_mode = "Default"` and plans a
> **destroy-and-recreate**, which will break replication. Always set `geo_replication` in
> `tfvars` **before** running `terraform import` or `terraform plan` for a secondary database.

### Additional `geo_replication` Effects

```hcl
# max_size_gb is null for secondary replicas (inherited from primary)
max_size_gb = var.geo_replication == null ? var.max_size_gb : null

# creation_source_database_id points to the primary database
creation_source_database_id = var.geo_replication == null
  ? null
  : data.azurerm_mssql_database.geo_replication_database.0.id
```

### Database `depends_on` and `time_sleep` Resources

| Resource | `count` conditional | `depends_on` |
|---|---|---|
| `azurerm_mssql_database.this` | always 1 | `data.azurerm_mssql_server.this` |
| `module.diagnostic_settings` | `var.enable_diagnostics ? 1 : 0` | `azurerm_mssql_database.this` |
| `time_sleep.deploy_completed` | always 1 | `azurerm_mssql_database.this`, `module.diagnostic_settings` |
| `null_resource.always_run_at_end` | always 1 | `time_sleep.deploy_completed` |

---

## Complete Import Sequence

Follow these steps **strictly in order**. Run `terraform plan` after completing each phase
and verify there are zero unexpected diffs before proceeding to the next phase.

---

### Phase 1 — Primary Server Infrastructure

#### Step 1 — Resource Group (Primary)

> Skip this step if `existing_resource_group` is set in `tfvars`. When it is set, the
> resource group is not managed by the module (`count = 0`).

```hcl
import {
  to = module.<primary_server_module>.azurerm_resource_group.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<SUB>-<LOCATION>-sql-<MALCODE>-<INDEX>"
}
```

#### Step 2 — User Assigned Identity (Primary)

This **must** be imported before the BYOK module and the SQL Server. The module computes
`local.default_consumer` from `azurerm_user_assigned_identity.this[0].principal_id`, which
feeds directly into `module.core-byok` as a consumer.

```hcl
import {
  to = module.<primary_server_module>.azurerm_user_assigned_identity.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-<SUB>-<LOCATION>-sql-<MALCODE>-<INDEX>"
}
```

#### Step 3 — BYOK Key (core-byok module resources)

The SQL Server references the BYOK key via:
```hcl
transparent_data_encryption_key_vault_key_id = module.core-byok[0].azure_key_ids[local.cmk_id_local]
```
where `local.cmk_id_local = format("%s-%s-byokv1", data.azurerm_subscription.current.display_name, var.location)`.

Import the Key Vault key and any role assignments or access policies managed by `core-byok`.
The exact resource addresses depend on the `core-byok` module's internal structure:

```hcl
import {
  to = module.<primary_server_module>.module.core-byok[0].<resource_type>.<resource_name>
  id = "<KEY_VAULT_KEY_OR_POLICY_RESOURCE_ID>"
}
```

#### Step 4 — Primary SQL Server

The server references both `azurerm_user_assigned_identity.this[0]` and
`module.core-byok[0]`. Steps 2 and 3 must be in state before this import is applied cleanly.

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_server.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<SUB>-<LOCATION>-sql-<MALCODE>-<INDEX>"
}
```

#### Step 5 — Primary Server Private Endpoint

```hcl
import {
  to = module.<primary_server_module>.azurerm_private_endpoint.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Network/privateEndpoints/<SUB>-<LOCATION>-sql-<MALCODE>-<INDEX>-pep"
}
```

#### Step 6 — Primary Server Auditing Policy and Diagnostic Setting

> **Diagnostic setting ID format:** The `azurerm_monitor_diagnostic_setting` resource uses a
> pipe character (`|`) as the separator between the target resource path and the diagnostic
> setting name. This is the format required by the AzureRM provider and differs from the
> standard Azure portal resource ID.

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_server_extended_auditing_policy.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/extendedAuditingSettings/default"
}

import {
  to = module.<primary_server_module>.azurerm_monitor_diagnostic_setting.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/databases/master|AZSQL_Audit"
}
```

---

### Phase 2 — Secondary Server Infrastructure

> **BYOK note for the secondary server:** The secondary server's BYOK key is **not** managed
> by a separate `core-byok` module call. The primary server's module uses
> `azapi_resource_action.update_azurekey` to push the primary key to the secondary server.
> Therefore, for the secondary server you only need to import the server itself and its UAI —
> there are no `module.core-byok` resources to import on the secondary side.

#### Step 7 — Resource Group (Secondary)

```hcl
import {
  to = module.<secondary_server_module>.azurerm_resource_group.this[0]
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SUB>-<SEC_LOCATION>-sql-<MALCODE>-<SEC_INDEX>"
}
```

#### Step 8 — User Assigned Identity (Secondary)

```hcl
import {
  to = module.<secondary_server_module>.azurerm_user_assigned_identity.this[0]
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-<SUB>-<SEC_LOCATION>-sql-<MALCODE>-<SEC_INDEX>"
}
```

#### Step 9 — Secondary SQL Server

```hcl
import {
  to = module.<secondary_server_module>.azurerm_mssql_server.this
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Sql/servers/<SUB>-<SEC_LOCATION>-sql-<MALCODE>-<SEC_INDEX>"
}
```

#### Step 10 — Secondary Server Private Endpoint

```hcl
import {
  to = module.<secondary_server_module>.azurerm_private_endpoint.this
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Network/privateEndpoints/<SUB>-<SEC_LOCATION>-sql-<MALCODE>-<SEC_INDEX>-pep"
}
```

#### Step 11 — Secondary Server Auditing Policy and Diagnostic Setting

```hcl
import {
  to = module.<secondary_server_module>.azurerm_mssql_server_extended_auditing_policy.this
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/extendedAuditingSettings/default"
}

import {
  to = module.<secondary_server_module>.azurerm_monitor_diagnostic_setting.this
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/databases/master|AZSQL_Audit"
}
```

---

### Phase 3 — Databases: Primary First, Then Secondary Replicas

#### Step 12 — Primary Databases (`create_mode = "Default"`)

Import all primary databases before importing any replicas and before importing the failover
group. The `geo_replication` variable must be `null` (or omitted) in the primary database
`tfvars` so `create_mode` resolves to `"Default"`.

```hcl
import {
  to = module.<primary_db_module>.azurerm_mssql_database.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/databases/<APPNAME>-<DATABASENAME>"
}
```

Repeat this block for every primary database.

#### Step 13 — Database Diagnostic Settings (Primary Databases)

```hcl
import {
  to = module.<primary_db_module>.module.diagnostic_settings[0].<diag_resource>
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/databases/<DB_NAME>|AZSQL"
}
```

#### Step 14 — Secondary Replica Databases (`create_mode = "OnlineSecondary"`)

> **Pre-condition:** Set `geo_replication` in each secondary database's `tfvars` **before**
> running `terraform plan` or `terraform import`. If `geo_replication` is null, Terraform
> resolves `create_mode = "Default"` and plans a destroy/recreate of the replica, which will
> break replication.

```hcl
# Required in secondary database tfvars before importing:
# geo_replication = {
#   source_sqlserver_index     = "<PRIMARY_SERVER_INDEX>"
#   source_location            = "<PRIMARY_LOCATION>"
#   source_resource_group_name = "<PRIMARY_RG_NAME>"
# }

import {
  to = module.<secondary_db_module>.azurerm_mssql_database.this
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/databases/<APPNAME>-<DATABASENAME>"
}
```

#### Step 15 — Database Diagnostic Settings (Secondary Replica Databases)

```hcl
import {
  to = module.<secondary_db_module>.module.diagnostic_settings[0].<diag_resource>
  id = "/subscriptions/<SEC_SUB_ID>/resourceGroups/<SEC_RG_NAME>/providers/Microsoft.Sql/servers/<SECONDARY_SERVER_NAME>/databases/<DB_NAME>|AZSQL"
}
```

---

### Phase 4 — Failover Group (Import Last)

The failover group **must be imported last** because:
- It references `azurerm_mssql_server.this.id` (primary server must be in state)
- It references `data.azurerm_mssql_server.failover_secondary[*].id` (secondary server must be in state)
- Its `databases` list references database IDs that must already be in state

#### Step 16 — Failover Group

The failover group name follows the pattern defined in `main.tf`:
```
<subscription_display_name>-<malcode>-<appname>-<failover_group_name>-fg
```

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_failover_group.fg[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/failoverGroups/<SUB>-<MALCODE>-<APPNAME>-<FG_NAME>-fg"
}
```

If multiple failover groups are configured (`length(var.failover_groups) > 1`), add an import
block for each using the correct index:

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_failover_group.fg[1]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/<RG_NAME>/providers/Microsoft.Sql/servers/<PRIMARY_SERVER_NAME>/failoverGroups/<SUB>-<MALCODE>-<APPNAME>-<FG2_NAME>-fg"
}
```

---

## Summary Table

| Step | Resource | Module | Notes |
|---|---|---|---|
| 1 | `azurerm_resource_group.this[0]` | Primary server | Skip if `existing_resource_group != null` |
| 2 | `azurerm_user_assigned_identity.this[0]` | Primary server | **Must be before BYOK and SQL Server** |
| 3 | `module.core-byok[0].*` | Primary server | Key Vault key + access policy/role |
| 4 | `azurerm_mssql_server.this` | Primary server | References UAI + BYOK key |
| 5 | `azurerm_private_endpoint.this` | Primary server | |
| 6 | Auditing policy + diagnostic setting | Primary server | |
| 7 | `azurerm_resource_group.this[0]` | Secondary server | Skip if `existing_resource_group != null` |
| 8 | `azurerm_user_assigned_identity.this[0]` | Secondary server | Key is *copied* from primary — no `core-byok` module |
| 9 | `azurerm_mssql_server.this` | Secondary server | |
| 10 | `azurerm_private_endpoint.this` | Secondary server | |
| 11 | Auditing policy + diagnostic setting | Secondary server | |
| 12 | `azurerm_mssql_database.this` (all primary DBs) | Primary DB modules | `create_mode = "Default"` — import before replicas |
| 13 | `module.diagnostic_settings[0].*` | Primary DB modules | |
| 14 | `azurerm_mssql_database.this` (all replica DBs) | Secondary DB modules | Set `geo_replication` in tfvars **first** |
| 15 | `module.diagnostic_settings[0].*` | Secondary DB modules | |
| 16 | `azurerm_mssql_failover_group.fg[*]` | Primary server | **Import last** — needs both servers + all DBs in state |

---

## Key Pitfalls

| Pitfall | What Happens | Fix |
|---|---|---|
| Importing secondary DB before primary DB is in state | `terraform plan` shows a diff trying to re-create the replica | Always import primary DBs first (Step 12 before Step 14) |
| Importing failover group before secondary server is in state | Plan error on `partner_server { id = ... }` — secondary server ID unknown | Complete Steps 1–11 before Step 16 |
| `geo_replication` not set in tfvars before importing secondary DB | Terraform resolves `create_mode = "Default"` and plans a destroy/recreate of the replica | Set `geo_replication` in tfvars **before** running any plan or import for the secondary DB |
| Attempting to import `azapi_resource_action.update_azurekey` | `azapi_resource_action` is an action resource with no persistent state — import is not supported | Leave it out of `import` blocks; it is re-executed idempotently on the next `terraform apply` |
| Attempting to import `azapi_resource_action.add_tags_to_fg_databases` | Same as above — action resource, not state-tracked | Leave it out; it re-runs as a PATCH on `terraform apply` |
| Importing primary server before UAI is in state | Plan shows a diff on `transparent_data_encryption_key_vault_key_id` | Import UAI (Step 2) and BYOK (Step 3) before server (Step 4) |
| Wrong failover group name format | Import ID not found in Azure | Use exact format: `<sub>-<malcode>-<appname>-<fg_name>-fg` as defined in the module |
| Importing `time_sleep` resources | `time_sleep` resources do not exist in Azure and cannot be imported | Never include `time_sleep` or `null_resource` in import blocks |

---

## What NOT to Import

The following resource types in the module are **not importable** because they represent
transient actions or have no corresponding Azure resource ID:

| Resource | Reason |
|---|---|
| `azapi_resource_action.update_azurekey` | Action-based (PUT); no persistent Azure state object |
| `azapi_resource_action.add_tags_to_fg_databases` | Action-based (PATCH); no persistent Azure state object |
| `azapi_resource_action.failover` (server-actions module) | Action-based (POST); one-time operation |
| `azapi_resource_action.delete_databases` (server-actions module) | Action-based (DELETE); one-time operation |
| `time_sleep.this` | Terraform-internal timer; no Azure resource |
| `time_sleep.wait_for_the_membership` | Terraform-internal timer; no Azure resource |
| `time_sleep.wait_for_failover_dbs` | Terraform-internal timer; no Azure resource |
| `time_sleep.deploy_completed` (database module) | Terraform-internal timer; no Azure resource |
| `null_resource.always_run_at_end` (database module) | Terraform-internal trigger; no Azure resource |
| `random_password.admin_password` | Cannot be imported; has no Azure resource ID. Migrate existing state via `terraform state mv` when moving workspaces, or regenerate and update the Azure SQL Server admin password to match. |

---

## `random_password` Handling

The `random_password.admin_password` resource in `core-azsql-server/main.tf` cannot be
imported. If you are migrating state to a new workspace (e.g. Terraform Cloud), use
`terraform state mv` to move the existing `random_password` resource between state files
rather than re-creating it.

If you are starting from scratch in a new state file, the password will be **regenerated**
by Terraform. In that case, you must update the actual SQL Server's admin password in Azure
to match the newly generated value, or set it to a known value using `terraform state rm`
followed by `az sql server update --admin-password`.

---

## Verifying Imports with `terraform plan`

After importing all resources, a correctly completed import should show zero resource
changes in plan output:

```bash
terraform plan -var-file="<primary_server>.tfvars"
# Expected: No changes. Your infrastructure matches the configuration.
```

If the plan shows unexpected diffs, common causes are:

1. **Tags differ** — Check `merge(var.tags, local.common_tags)` matches the tags on the
   existing Azure resource.
2. **`geo_replication` not set** on secondary databases — Terraform plans `create_mode =
   "Default"` instead of `"OnlineSecondary"`.
3. **UAI or BYOK key not in state** — Server shows diff on
   `transparent_data_encryption_key_vault_key_id`.
4. **Failover group databases list mismatch** — Verify the `databases` list in
   `var.failover_groups` matches the databases actually enrolled in the failover group in
   Azure.
