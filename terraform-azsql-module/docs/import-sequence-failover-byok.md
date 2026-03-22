# Azure SQL Server – Failover Group + BYOK: Terraform Import Sequence

## Overview

This document provides a complete import sequence and code-level analysis for importing
Azure SQL Server deployments that combine:

- A **Failover Group** linking a primary SQL server to a secondary SQL server
- **BYOK (Bring Your Own Key / Customer Managed Key)** encryption, where the primary
  server's key is copied to the secondary server via `azapi_resource_action.update_azurekey`

The sequence is derived directly from the `depends_on` chains, locals, and resource
definitions in the following module files:

| File | Purpose |
|---|---|
| `modules/core-azsql-server/main.tf` | Server, UAI, BYOK, failover group, key-copy action |
| `modules/core-azsql-server/variables.tf` | `byok`, `byok_secondary_servers`, `byok_index`, `failover_groups` variable definitions |
| `modules/core-azsql-database/main.tf` | Database resource, `create_mode` logic, geo-replication data blocks |
| `modules/core-azsql-database/variables.tf` | `geo_replication` variable definition |

---

## Part 1: Code Analysis

### 1.1 `depends_on` Chains

#### `azurerm_mssql_server.this`

```hcl
depends_on = [azurerm_resource_group.this, module.core-byok, time_sleep.wait_for_the_membership]
```

The full resolved chain is:

```
azurerm_resource_group.this
  └── azurerm_user_assigned_identity.this[0]   (depends_on: azurerm_resource_group.this)
        └── module.core-byok[0]                (implicit: consumes UAI principal_id)
              └── time_sleep.wait_for_the_membership[0]  (depends_on: [UAI, core-byok])
                    └── azurerm_mssql_server.this
```

#### `module.core-byok`

No explicit `depends_on` is declared on the `module.core-byok` block itself. It receives
the `consumers` argument which is computed from:

```hcl
consumers = concat(local.default_consumer, local.secondary_server_consumers, local.secondary_server_consumers1)
```

This creates an implicit dependency on:
- `azurerm_user_assigned_identity.this[0]` (via `local.default_consumer`)
- `data.azurerm_user_assigned_identity.secondary_byok[*]` (via `local.secondary_server_consumers`)

#### `time_sleep.wait_for_the_membership`

```hcl
count           = var.byok == true ? 1 : 0
create_duration = "120s"
depends_on      = [azurerm_user_assigned_identity.this, module.core-byok]
```

#### `azurerm_mssql_failover_group.fg`

No explicit `depends_on` block. It has implicit dependencies through its argument references:

```hcl
server_id = azurerm_mssql_server.this.id          // implicit dep on primary server
databases = formatlist("%s/databases/%s",
  azurerm_mssql_server.this.id, ...)               // implicit dep on primary server
partner_server {
  id = data.azurerm_mssql_server.failover_secondary[count.index].id  // implicit dep on secondary server data
}
```

`data.azurerm_mssql_server.failover_secondary` has:

```hcl
depends_on = [azurerm_mssql_server.this]
```

---

### 1.2 Local Value Resolutions

#### `local.cmk_id_local`

```hcl
cmk_id_local = format("%s-%s-byokv1", data.azurerm_subscription.current.display_name, var.location)
```

Example: `e4001-eastus2-byokv1`

This string is used as the key into `module.core-byok[0].azure_key_ids` to retrieve the
Key Vault key URI that is assigned to the server's TDE setting.

#### `local.default_consumer`

```hcl
default_consumer = [{
  identity     = var.byok == true ? azurerm_user_assigned_identity.this[0].principal_id : null
  subscription = data.azurerm_subscription.current.display_name
  location     = var.location
}]
```

This grants the **primary server's UAI** access to the primary subscription's Key Vault key.

#### `local.secondary_server_consumers`

```hcl
secondary_server_consumers = var.byok_secondary_servers == null ? [] : [for i, x in var.byok_secondary_servers : {
  identity     = data.azurerm_user_assigned_identity.secondary_byok[i].principal_id
  subscription = data.azurerm_subscription.current.display_name
  location     = var.location
}]
```

This grants the **secondary server's UAI** access to the **primary subscription's** Key
Vault key (so the secondary server identity can use the same key after it is copied over).

#### `local.secondary_server_consumers1`

```hcl
secondary_server_consumers1 = var.byok_secondary_servers == null ? [] : [for i, x in var.byok_secondary_servers : {
  identity     = azurerm_user_assigned_identity.this[0].principal_id
  subscription = var.byok_secondary_servers[i].subscription_name
  location     = var.byok_secondary_servers[i].location
}]
```

This grants the **primary server's UAI** access to the **secondary subscription's** Key
Vault (cross-subscription key vault access grant for the primary identity).

---

### 1.3 Name Format Strings

#### SQL Server name (primary)

```hcl
sqlserver_name = format("%s-%s-sql-%s-%s",
  data.azurerm_subscription.current.display_name,
  var.location,
  var.malcode,
  var.sqlserver_index)
```

Example: `e4001-eastus2-sql-tdai-1`

#### Secondary location derivation

```hcl
secondary_location = var.location == "eastus2" ? "centralus" : "eastus2"
```

The secondary server is always in the paired region within the **same subscription**.

#### Secondary server name (in `data.azurerm_mssql_server.failover_secondary`)

```hcl
name = format("%s-%s-sql-%s-%s",
  data.azurerm_subscription.current.display_name,
  local.secondary_location,
  var.malcode,
  var.failover_groups[count.index].secondary_server_index)
resource_group_name = format("%s-%s-sql-%s-%s",
  data.azurerm_subscription.current.display_name,
  local.secondary_location,
  var.malcode,
  var.failover_groups[count.index].secondary_server_index)
```

Example (primary in `eastus2`): `e4001-centralus-sql-tdai-1`

#### Failover group name

```hcl
name = format("%s-%s-%s-%s-%s",
  data.azurerm_subscription.current.display_name,
  var.malcode,
  var.appname,
  var.failover_groups[count.index].failover_group_name,
  "fg")
```

Example: `e4001-tdai-mads-demofailover78-fg`

---

### 1.4 `azurerm_user_assigned_identity.this` References

The UAI resource (`azurerm_user_assigned_identity.this[0]`) is referenced in:

| Resource / Local | Attribute Used | Conditional |
|---|---|---|
| `azurerm_mssql_server.this` | `.id` → `identity_ids`, `primary_user_assigned_identity_id` | `var.byok == true` |
| `azurerm_mssql_server.this` | `.id` → `module.core-byok[0].azure_key_ids[...]` (via TDE key) | `var.byok == true` |
| `time_sleep.wait_for_the_membership` | `depends_on` | `count = var.byok == true ? 1 : 0` |
| `local.default_consumer` | `.principal_id` | `var.byok == true` guard |
| `local.secondary_server_consumers1` | `.principal_id` | `var.byok_secondary_servers != null` |

#### `transparent_data_encryption_key_vault_key_id` on `azurerm_mssql_server.this`

```hcl
transparent_data_encryption_key_vault_key_id = var.byok == true ? module.core-byok[0].azure_key_ids[local.cmk_id_local] : null
```

Resolves to the Key Vault key URI output from `module.core-byok`, keyed by
`local.cmk_id_local` (e.g. `e4001-eastus2-byokv1`). When `var.byok == false` this is
`null` and no CMK is configured.

---

### 1.5 `create_mode` Logic (Database Module – Full Ternary Chain)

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

Priority order (first non-null variable wins):

| Priority | Variable Set | `create_mode` Value |
|---|---|---|
| 1 (highest) | `restore_point_in_time` | `"PointInTimeRestore"` |
| 2 | `restore_database` | `"Restore"` |
| 3 | `recover_database` | `"Recovery"` |
| 4 | `copy_database` | `"Copy"` |
| 5 | `geo_replication` | `"OnlineSecondary"` |
| 6 (default) | all null | `"Default"` |

For geo-replicated (secondary) databases in a failover group, `geo_replication` must be
set and all higher-priority variables must remain `null` so that `create_mode` resolves to
`"OnlineSecondary"`.

---

### 1.6 `geo_replication` Variable Definition

```hcl
variable "geo_replication" {
  description = "Geo replication for database"
  type = object({
    source_sqlserver_index     = string
    source_location            = string
    source_resource_group_name = string
  })
  default = null
}
```

The secondary database module uses this to:
1. Look up the primary server via `data.azurerm_mssql_server.geo_replication_server`
2. Look up the primary database via `data.azurerm_mssql_database.geo_replication_database`
3. Set `creation_source_database_id` to the primary database ID

---

## Part 2: Import Sequence – SQL Server + Failover Group + BYOK

### Architecture being imported

```
Primary Subscription (e.g. e4001 / eastus2)
├── Resource Group: e4001-eastus2-sql-<malcode>-<idx>
│   ├── UAI: uaid-e4001-eastus2-sql-<malcode>-<idx>
│   ├── SQL Server (primary): e4001-eastus2-sql-<malcode>-<idx>   [BYOK TDE key]
│   │   ├── Database 1 (primary): <appname>-<db1>
│   │   └── Database 2 (primary): <appname>-<db2>
│   ├── Private Endpoint: e4001-eastus2-sql-<malcode>-<idx>-pep
│   └── Failover Group: e4001-<malcode>-<appname>-<fg_name>-fg
│       └── partner_server → secondary server (same subscription, centralus)
│
└── Resource Group: e4001-centralus-sql-<malcode>-<sec_idx>
    ├── UAI: uaid-e4001-centralus-sql-<malcode>-<sec_idx>          [key COPIED from primary]
    ├── SQL Server (secondary): e4001-centralus-sql-<malcode>-<sec_idx>
    │   ├── Database 1 (replica): <appname>-<db1>   [create_mode=OnlineSecondary]
    │   └── Database 2 (replica): <appname>-<db2>   [create_mode=OnlineSecondary]
    └── Private Endpoint: e4001-centralus-sql-<malcode>-<sec_idx>-pep
```

> **Note:** The failover group secondary server uses `local.secondary_location` which is
> derived automatically (`eastus2 ↔ centralus`). The secondary server lives in the **same
> subscription** as the primary. `byok_secondary_servers` governs cross-subscription key
> copying; within-subscription failover groups only use `failover_groups`.

---

### Step-by-step import sequence

Run `terraform plan` after completing each phase and confirm zero unplanned changes before
proceeding to the next phase.

---

#### PHASE 1 – Primary Server Infrastructure

**Step 1 – Primary Resource Group** *(skip if `existing_resource_group` is set in tfvars)*

```hcl
import {
  to = module.<primary_server_module>.azurerm_resource_group.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>"
}
```

---

**Step 2 – Primary User Assigned Identity**

> Must be imported **before** `module.core-byok` and `azurerm_mssql_server.this`.
> The `depends_on` chain for the server starts here.

```hcl
import {
  to = module.<primary_server_module>.azurerm_user_assigned_identity.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-e4001-eastus2-sql-<malcode>-<idx>"
}
```

---

**Step 3 – BYOK Key Vault Key (`module.core-byok[0]`)**

Import the resources managed inside the `core-byok` module (exact addresses depend on the
`core-byok` module internals). Typical resources to import:

```hcl
// Key Vault key – keyed by local.cmk_id_local = "e4001-eastus2-byokv1"
import {
  to = module.<primary_server_module>.module.core-byok[0].<key_resource_address>
  id = "<KEY_VAULT_KEY_ID>"
}

// Key Vault access policy or role assignment granting UAI access
import {
  to = module.<primary_server_module>.module.core-byok[0].<access_policy_or_rbac_address>
  id = "<ACCESS_POLICY_OR_RA_ID>"
}
```

> The key ID used by the server is resolved via:
> ```hcl
> module.core-byok[0].azure_key_ids["e4001-eastus2-byokv1"]
> ```
> Confirm the key URI matches what is configured on the Azure SQL Server in the portal
> before proceeding.

---

**Step 4 – Primary SQL Server**

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_server.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Sql/servers/e4001-eastus2-sql-<malcode>-<idx>"
}
```

---

**Step 5 – Primary Server Private Endpoint**

```hcl
import {
  to = module.<primary_server_module>.azurerm_private_endpoint.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Network/privateEndpoints/e4001-eastus2-sql-<malcode>-<idx>-pep"
}
```

---

**Step 6 – Primary Server Auditing Policy**

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_server_extended_auditing_policy.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Sql/servers/e4001-eastus2-sql-<malcode>-<idx>/extendedAuditingSettings/default"
}
```

---

**Step 7 – Primary Server Diagnostic Settings**

```hcl
import {
  to = module.<primary_server_module>.azurerm_monitor_diagnostic_setting.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Sql/servers/e4001-eastus2-sql-<malcode>-<idx>/databases/master|AZSQL_Audit"
}
```

---

#### PHASE 2 – Secondary Server Infrastructure

**Step 8 – Secondary Resource Group** *(skip if `existing_resource_group` is set)*

```hcl
import {
  to = module.<secondary_server_module>.azurerm_resource_group.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>"
}
```

> The secondary server is in the **same subscription**, different region (`centralus` when
> primary is `eastus2`, or `eastus2` when primary is `centralus`).

---

**Step 9 – Secondary User Assigned Identity**

```hcl
import {
  to = module.<secondary_server_module>.azurerm_user_assigned_identity.this[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/uaid-e4001-centralus-sql-<malcode>-<sec_idx>"
}
```

> **BYOK note for the secondary server within the same subscription:**
> The secondary server's BYOK key was copied to it by the primary server module via
> `azapi_resource_action.update_azurekey`. The secondary server does **not** have its own
> `module.core-byok` — it uses the key that was pushed to it. The secondary server's UAI
> must have been granted access to the primary's Key Vault key (handled by
> `local.secondary_server_consumers` in the primary module). No separate BYOK module
> import is needed for the secondary server.
>
> **BYOK note for cross-subscription (`byok_secondary_servers`):**
> If `byok_secondary_servers` is set (cross-subscription key copy), the primary module
> also imports its UAI's access to the secondary subscription's Key Vault
> (`local.secondary_server_consumers1`). Verify the `module.core-byok[0]` import in
> Step 3 covered all three consumer grants.

---

**Step 10 – Secondary SQL Server**

```hcl
import {
  to = module.<secondary_server_module>.azurerm_mssql_server.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.Sql/servers/e4001-centralus-sql-<malcode>-<sec_idx>"
}
```

---

**Step 11 – Secondary Server Private Endpoint**

```hcl
import {
  to = module.<secondary_server_module>.azurerm_private_endpoint.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.Network/privateEndpoints/e4001-centralus-sql-<malcode>-<sec_idx>-pep"
}
```

---

**Step 12 – Secondary Server Auditing Policy and Diagnostic Settings**

```hcl
import {
  to = module.<secondary_server_module>.azurerm_mssql_server_extended_auditing_policy.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.Sql/servers/e4001-centralus-sql-<malcode>-<sec_idx>/extendedAuditingSettings/default"
}

import {
  to = module.<secondary_server_module>.azurerm_monitor_diagnostic_setting.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.Sql/servers/e4001-centralus-sql-<malcode>-<sec_idx>/databases/master|AZSQL_Audit"
}
```

---

#### PHASE 3 – Primary Databases

> Import all primary databases before any secondary replica databases.

**Step 13 – Primary Database(s)**

For each primary database (`create_mode = "Default"`, all replication variables are `null`):

```hcl
import {
  to = module.<primary_db_module_db1>.azurerm_mssql_database.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Sql/servers/e4001-eastus2-sql-<malcode>-<idx>/databases/<appname>-<db1>"
}
```

Ensure **tfvars for each primary database module** has:

```hcl
geo_replication         = null   # must be null so create_mode = "Default"
restore_point_in_time   = null
restore_database        = null
recover_database        = null
copy_database           = null
```

---

#### PHASE 4 – Secondary Replica Databases

> **Critical prerequisite:** Set `geo_replication` in tfvars for each secondary database
> module **before** running `terraform import` or `terraform plan`. If `geo_replication`
> is `null`, Terraform resolves `create_mode = "Default"` and will plan a destroy/recreate
> of the live replica.

**Step 14 – Set `geo_replication` in secondary database tfvars**

```hcl
# In secondary database module's tfvars:
geo_replication = {
  source_sqlserver_index     = "<primary_server_index>"   # e.g. "1"
  source_location            = "eastus2"                   # primary server's location
  source_resource_group_name = "e4001-eastus2-sql-<malcode>-<idx>"
}
```

**Step 15 – Secondary Replica Database(s)**

For each secondary replica database (`create_mode = "OnlineSecondary"`):

```hcl
import {
  to = module.<secondary_db_module_db1>.azurerm_mssql_database.this
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-centralus-sql-<malcode>-<sec_idx>/providers/Microsoft.Sql/servers/e4001-centralus-sql-<malcode>-<sec_idx>/databases/<appname>-<db1>"
}
```

---

#### PHASE 5 – Failover Group

> **Import last.** Requires both the primary server (`azurerm_mssql_server.this`) and the
> secondary server (`data.azurerm_mssql_server.failover_secondary`) to be in Terraform
> state. The failover group resource also references the primary server ID for the
> `databases` list, so all primary databases must be in state too.

**Step 16 – Failover Group**

```hcl
import {
  to = module.<primary_server_module>.azurerm_mssql_failover_group.fg[0]
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/e4001-eastus2-sql-<malcode>-<idx>/providers/Microsoft.Sql/servers/e4001-eastus2-sql-<malcode>-<idx>/failoverGroups/e4001-<malcode>-<appname>-<failover_group_name>-fg"
}
```

> The failover group name follows the exact format:
> ```
> format("%s-%s-%s-%s-%s", <subscription_display_name>, <malcode>, <appname>, <failover_group_name_var>, "fg")
> ```
> Example: `e4001-tdai-mads-demofailover78-fg`

---

#### PHASE 6 – Database Diagnostic Settings

**Step 17 – Diagnostic settings for each database (primary and secondary)**

```hcl
// Primary database diagnostics
import {
  to = module.<primary_db_module_db1>.module.diagnostic_settings[0].<diagnostic_resource>
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/.../providers/Microsoft.Sql/servers/.../databases/<appname>-<db1>|AZSQL"
}

// Secondary replica database diagnostics
import {
  to = module.<secondary_db_module_db1>.module.diagnostic_settings[0].<diagnostic_resource>
  id = "/subscriptions/<PRIMARY_SUB_ID>/resourceGroups/.../providers/Microsoft.Sql/servers/.../databases/<appname>-<db1>|AZSQL"
}
```

---

### Complete Import Order Summary

| Step | Phase | Resource | Where imported | Required before step |
|---|---|---|---|---|
| 1 | Primary server | `azurerm_resource_group.this[0]` | Primary server module | – |
| 2 | Primary server | `azurerm_user_assigned_identity.this[0]` | Primary server module | Step 1 |
| 3 | Primary server | `module.core-byok[0]` resources | Primary server module | Step 2 |
| 4 | Primary server | `azurerm_mssql_server.this` | Primary server module | Steps 1–3 |
| 5 | Primary server | `azurerm_private_endpoint.this` | Primary server module | Step 4 |
| 6 | Primary server | `azurerm_mssql_server_extended_auditing_policy.this` | Primary server module | Step 4 |
| 7 | Primary server | `azurerm_monitor_diagnostic_setting.this` | Primary server module | Step 4 |
| 8 | Secondary server | `azurerm_resource_group.this[0]` | Secondary server module | – |
| 9 | Secondary server | `azurerm_user_assigned_identity.this[0]` | Secondary server module | Step 8 |
| 10 | Secondary server | `azurerm_mssql_server.this` | Secondary server module | Steps 8–9 |
| 11 | Secondary server | `azurerm_private_endpoint.this` | Secondary server module | Step 10 |
| 12 | Secondary server | Auditing + diagnostics | Secondary server module | Step 10 |
| 13 | Primary databases | `azurerm_mssql_database.this` (all primary DBs) | Primary DB modules | Step 4 |
| 14 | Secondary databases | Set `geo_replication` in tfvars | (tfvars change) | Before step 15 |
| 15 | Secondary databases | `azurerm_mssql_database.this` (all replicas) | Secondary DB modules | Steps 10, 13 |
| 16 | Failover group | `azurerm_mssql_failover_group.fg[0]` | Primary server module | Steps 4, 10, 13 |
| 17 | Diagnostics | `module.diagnostic_settings[0].*` (each DB) | DB modules | Steps 13, 15 |

---

## Part 3: Special Cases and Pitfalls

### 3.1 `azapi_resource_action.update_azurekey` Cannot Be Imported

```hcl
resource "azapi_resource_action" "update_azurekey" {
  count       = var.byok_secondary_servers == null ? 0 : length(var.byok_secondary_servers)
  type        = "Microsoft.Sql/servers@2023-05-01-preview"
  method      = "PUT"
  resource_id = data.azurerm_mssql_server.byok_secondary_servers[count.index].id
  action      = format("Keys/%s", data.azapi_resource_action.get_this_azurekey.output.value.0.name)
  ...
}
```

`azapi_resource_action` resources represent **API call actions**, not persistent Azure
state objects. They **cannot be imported** into Terraform state. After all other resources
are imported and `terraform apply` is run, Terraform will re-execute the PUT call. Since
the key is already present on the secondary server, this is an **idempotent, safe
operation** — it simply re-confirms the key assignment and causes no disruption to
replication.

**Do not include `azapi_resource_action.update_azurekey` in your `import.tf`.**

### 3.2 `geo_replication` Must Be Set Before Importing Secondary Databases

If `geo_replication` is `null` when `terraform plan` is run for the secondary database
module, the `create_mode` local resolves to `"Default"`. Terraform will then plan a
**destroy and recreate** of the live replica database, which would break the replication
relationship.

Always set `geo_replication` in the secondary database module's tfvars file before running
any `terraform plan` or `terraform import` command for the secondary databases.

### 3.3 Failover Group Depends on Secondary Server State

`data.azurerm_mssql_server.failover_secondary` has `depends_on = [azurerm_mssql_server.this]`
and is referenced as the `partner_server.id` in `azurerm_mssql_failover_group.fg`. If the
secondary server is not yet in Terraform state when the failover group is planned, the data
source cannot resolve and Terraform will error. Always complete the secondary server import
(Steps 8–12) before importing the failover group (Step 16).

### 3.4 BYOK Key Index (`local.cmk_id_local`) Must Match Imported Key

The key used by the server is retrieved from `module.core-byok[0].azure_key_ids` using the
key `local.cmk_id_local = format("%s-%s-byokv1", <subscription_display_name>, <location>)`.

Before importing `azurerm_mssql_server.this`, verify that:
1. The BYOK module import in Step 3 correctly placed the Key Vault key into state under
   the `azure_key_ids` map.
2. The key URI stored under `azure_key_ids["e4001-eastus2-byokv1"]` matches the URI
   configured on the live SQL Server (visible in Azure Portal → SQL Server →
   Transparent Data Encryption).

### 3.5 Secondary Server Name Derivation

The secondary location is computed automatically:

```hcl
secondary_location = var.location == "eastus2" ? "centralus" : "eastus2"
```

If the primary server is in `eastus2`, the secondary is expected in `centralus`, and vice
versa. This is **not configurable** — any secondary server in a different location pairing
will not be found by `data.azurerm_mssql_server.failover_secondary` and will require a
module code change.

---

## Part 4: Common Errors and Resolutions

| Error Symptom | Root Cause | Resolution |
|---|---|---|
| Plan shows `create_mode` diff for secondary DB | `geo_replication` not set in tfvars | Set `geo_replication` before running plan (Step 14) |
| `partner_server.id` unknown after import | Secondary server not in state | Complete Steps 8–12 before importing failover group |
| `transparent_data_encryption_key_vault_key_id` diff on server | BYOK key not in state or wrong key index | Verify BYOK module import (Step 3) and `cmk_id_local` key format |
| `azapi_resource_action.update_azurekey` import error | Action resources are not importable | Omit from import.tf; it runs idempotently on next apply |
| Secondary server not found by data source | Wrong `secondary_server_index` or region pairing | Verify `var.failover_groups[*].secondary_server_index` and that `secondary_location` resolves correctly |
| Failover group ID not found in Azure | Wrong name format | Use exact format: `<sub>-<malcode>-<appname>-<fg_name_var>-fg` |
| UAI plan diff after server import | UAI imported after server | Always import UAI (Step 2) before server (Step 4) |
| `max_size_gb` diff on secondary replica DB | `max_size_gb` set in tfvars for replica | Set `max_size_gb` to `null` for secondary DB (module enforces `null` when `geo_replication != null`) |
