# Azure Service Import Workflow - Copilot Instructions

## Overview
This document provides comprehensive instructions for creating an automated Azure service import workflow using Terraform. The workflow transforms Azure service specifications from BitBucket repositories into Terraform-ready configurations with import statements.

## Workflow Architecture

### Process Flow
```
BitBucket Repository (spec.yml) 
    ↓
Step 1: Extract & Parse Specs
    ↓
Step 2: Generate Terraform Module (Jinja Templates)
    ↓
Step 3: Convert Specs to terraform.tfvars
    ↓
Step 4: Generate import.tf (Azure CLI-based import statements)
    ↓
Terraform Import & Apply
```

---

## Step 1: Create spec.yml Schema from BitBucket Repository

### Purpose
Define a structured YAML specification schema that captures all Azure service configurations from a BitBucket repository.

### Schema Structure

```yaml
# Example: Azure Storage Account Specification
azure:
  method: paas
  parameters:
    namingConventionVersion: 2.0
    index: 1
    storageAccountName: <sa-name>
    storageAccountType: Standard_GZRS
    storageAccountKind: StorageV2
    accessTier: Hot
    isHnsEnabled: true|false
    minimumTlsVersion: TLS1_2
    allowSharedKeyAccess: false
    isNfsV3Enabled: false
    allowCrossTenantReplication: false
    isInfraEncryptionEnabled: false
    
    # Blob Properties
    settings:
      deleteRetentionPolicy:
        enabled: true
        days: 7
      containerDeleteRetentionPolicy:
        enabled: true
        days: 7
      changeFeed:
        enabled: true
        retentionInDays: 30
      
    # Container/Service Names
    containerNames:
      - container1
      - container2
    queueNames: []
    tableNames: []
    
    # Event Subscriptions
    systemTopicName: <topic-name>
    eventSubscription: []
    
    # Policies
    inventoryPolicyRules: []
    policyRules: []
    
    # Tags
    tagDefs:
      Environment: "production"
      CostCenter: "1234"

td:
  componentName: storage
  storageAccountIdentifier: <identifier>
  location: eastus2
  
  # Service Enablement
  isQueueStorageEnabled: false
  isTableStorageEnabled: false
  isFileStorageEnabled: false
  isNonCMKStorageAccount: false
  unityCatalogAccessAuthorized: false
  
  # Permissions & IAM
  permissions:
    service_access:
      ro:
        roles: ["Storage Blob Data Reader"]
      rw:
        roles: ["Storage Blob Data Contributor"]
  
  topLevelRoleAssignment:
    blob:
      - permission: RO
      - permission: RW
    queue: []
    table: []
  
  # Blob Container IAM
  blobIamRoleAssignment:
    - containerName: container1
      permissions:
        - permission: RO
        - permission: RW
  
  # ADLS Gen2 Specific
  directoryStructure:
    - fileSystemName: filesystem1
      acl_container:
        - group_permission: rwx
          default_permission: rwx
          ad_group_membership:
            sp:
              - SP_ADB_APP_NAME_PRD
  
  # Network Rules
  directResourceAccess: []
  
  # IAM Assignments
  iamRoleAssignment: {}
```

### Implementation Guide

#### Key Components

1. **Azure Parameters Section**
   - Contains all Azure-native resource properties
   - Maps directly to Azure Resource Manager (ARM) properties
   - Use naming convention version 2.0 for modern deployments

2. **TD (Technical Design) Section**
   - Contains custom organizational requirements
   - Defines IAM, networking, and service enablement flags
   - Includes directory structures for ADLS Gen2

3. **Onboarding File Reference**
   - Separate file: `azure-lob-apps/<repo-name>.yml`
   - Contains subscription details, private endpoints, BYOK keys
   - Lookup mapping: `storageAccountIdentifier` → onboarding data

#### Parsing Implementation

```python
import yaml
from collections import defaultdict

def parse_input_file(input_file):
    """Parse input file with format: <resource_name>:<spec_file_path>"""
    resource_map = defaultdict(list)
    with open(input_file, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            resource_name, file_path = line.split(":")
            resource_map[resource_name.strip()].append(file_path.strip())
    return resource_map

def load_specs(spec_file):
    """Load YAML spec file"""
    try:
        with open(spec_file, encoding='utf8') as f:
            specs = yaml.load(f, Loader=yaml.FullLoader)
        return specs
    except Exception as e:
        print(f"ERROR loading spec file {spec_file}: {e}")
        return {}

def load_onboarding_file(repo_name):
    """Load onboarding file for additional resource data"""
    onboarding_path = f"./azure-lob-apps/{repo_name}.yml"
    if not os.path.exists(onboarding_path):
        return {}
    return load_specs(onboarding_path)
```

---

## Step 2: Generate Jinja Templates for Terraform Module

### Purpose
Create reusable Jinja2 templates that generate Terraform configuration files (main.tf, variables.tf, outputs.tf, import.tf) from parsed specifications.

### Template Structure

```
templates/
├── storage_account_template.j2    # Generates terraform.tfvars
├── adls_paths_template.j2         # Generates ADLS-specific vars
├── tf_import_template.j2          # Generates import.tf
└── composition/
    ├── sa_composition/            # Storage Account compositions
    └── path_composition/          # Path compositions
```

### Template 1: storage_account_template.j2

```jinja
# -
# - Azure Storage Account - Composition Variables Inputs
# -

## =====================================================================================================================
## IMPORTANT:
## - TODO: PLEASE REVIEW, UPDATE AND ENSURE CORRECTNESS BEFORE APPLYING.
## - This tfvars file was generated from the following EDP-XL YAML spec files:
{% for file_name in source_yaml_files %}
#       - {{ file_name }}
{% endfor %}
## =====================================================================================================================

## General Configuration
## -------------------------------------
location    = "{{ location }}"
projectid   = "<your-project-id>"
tags        = {{ tags }}
sleep_time  = "{{ sleep_time }}"

## Resource Group | Account Properties
## -------------------------------------
use_existing_resource_group = true
{% if resource_group_suffix %}
resource_group_suffix = "{{ resource_group_suffix }}"
{% else %}
resource_group_name   = "{{ resource_group_name }}"
{% endif %}
force_replace         = false
storage_account       = {{ storage_account }}

## Top-level Permissions - Core-IAM
## -------------------------------------
top_level_permissions = {{ top_level_permissions }}

{% if containers %}
## Storage Services: Containers
## -------------------------------------
containers  = {{ containers }}
{% endif %}

{% if queues %}
## Storage Services: Queues
## -------------------------------------
queues = {{ queues }}
{% endif %}

{% if tables %}
## Storage Services: Tables
## -------------------------------------
tables = {{ tables }}
{% endif %}

{% if adls_containers %}
## ADLS Gen2: Filesystems and Paths
## -------------------------------------
adls_containers = {{ adls_containers }}
{% endif %}

{% if network_rules %}
## Network Rules
## -------------------------------------
network_rules = {{ network_rules }}
{% endif %}

{% if pep_subnets %}
## Private Endpoints
## -------------------------------------
pep_subnets = {{ pep_subnets }}
{% endif %}

{% if event_subscription %}
## Event Subscriptions
## -------------------------------------
system_topic_name   = "{{ system_topic_name }}"
event_subscription = {{ event_subscription }}
{% endif %}

{% if management_policy %}
## Lifecycle Management Policy
## -------------------------------------
management_policy = {{ management_policy }}
{% endif %}

{% if inventory_policy %}
## Blob Inventory Policy
## -------------------------------------
inventory_policy = {{ inventory_policy }}
{% endif %}
```

### Template 2: tf_import_template.j2

```jinja
# -
# - Azure Resource Import Statements
# -

## =====================================================================================================================
## IMPORTANT:
## - TODO: REVIEW AND UPDATE BEFORE RUNNING TERRAFORM IMPORT
## - This import file goes with TFVARS file: {{ tfvars_file }}
## - Ensure resource group follows naming convention:
##   * NON-ADLS: <subscription>-<location>-asa-<malcode>-<suffix>
##   * ADLS: <subscription>-<location>-adls-<malcode>-<suffix>
## - DO NOT MERGE PR WITH THIS FILE UNTIL TERRAFORM PLAN IS VERIFIED
## =====================================================================================================================

{% for k, v in tf_import_cmds.items() %}
## {{ v.description }}
## ------------------------------------------------
{% for cmd in v.commands %}
import {
  to = {{ cmd.to }}
  id = "{{ cmd.id }}"{{ cmd.comment | default('') }}
}

{% endfor %}
{% endfor %}
```

### Template Usage

```python
from jinja2 import Environment, FileSystemLoader
import json

# Setup Jinja2 environment
template_dir = "./templates"
jinja_env = Environment(
    loader=FileSystemLoader(template_dir),
    trim_blocks=True,
    lstrip_blocks=True
)

def create_tfvars_file(resource_name, template_file, data, output_dir, output_filename):
    """Generate tfvars file from Jinja2 template"""
    
    # Load template
    template = jinja_env.get_template(template_file)
    
    # Render template with data
    rendered_content = template.render(**data)
    
    # Create output directory
    os.makedirs(output_dir, exist_ok=True)
    
    # Write output file
    output_path = os.path.join(output_dir, output_filename)
    with open(output_path, 'w', encoding='utf-8') as f:
        f.write(rendered_content)
    
    print(f"Generated: {output_path}")
    return output_path
```

### Module Files Structure

#### main.tf
```terraform
# Reference module for Azure service
module "lob-storage-account" {
  source = "git::https://code.td.com/scm/terraform/azure-storage-module.git?ref=v1.0.0"
  
  # Pass variables from terraform.tfvars
  location                    = var.location
  resource_group_name         = var.resource_group_name
  storage_account            = var.storage_account
  top_level_permissions      = var.top_level_permissions
  containers                 = var.containers
  network_rules              = var.network_rules
  pep_subnets               = var.pep_subnets
  tags                       = var.tags
}
```

#### variables.tf
```terraform
variable "location" {
  type        = string
  description = "Azure region for resource deployment"
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
}

variable "storage_account" {
  type        = any
  description = "Storage account configuration object"
}

variable "top_level_permissions" {
  type        = any
  description = "Top-level IAM permissions"
  default     = {}
}

variable "containers" {
  type        = list(any)
  description = "List of blob containers"
  default     = []
}

variable "network_rules" {
  type        = any
  description = "Network access rules"
  default     = {}
}

variable "pep_subnets" {
  type        = any
  description = "Private endpoint subnet configurations"
  default     = {}
}

variable "tags" {
  type        = map(string)
  description = "Resource tags"
  default     = {}
}
```

#### outputs.tf
```terraform
output "storage_account_id" {
  description = "Resource ID of the storage account"
  value       = module.lob-storage-account.storage_account_id
}

output "storage_account_name" {
  description = "Name of the storage account"
  value       = module.lob-storage-account.storage_account_name
}

output "primary_endpoints" {
  description = "Primary service endpoints"
  value       = module.lob-storage-account.primary_endpoints
}

output "container_ids" {
  description = "Map of container names to resource IDs"
  value       = module.lob-storage-account.container_ids
}
```

---

## Step 3: Parse Spec File and Convert to terraform.tfvars

### Purpose
Transform YAML specifications into Terraform variable format with proper data type conversion and validation.

### Implementation

```python
import json
import copy

# IAM Permission Mapping
perm_map = {
    "blob": {
        "RO": "Storage Blob Data Reader",
        "RW": "Storage Blob Data Contributor"
    },
    "queue": {
        "RO": "Storage Queue Data Reader",
        "RW": "Storage Queue Data Contributor"
    },
    "table": {
        "RO": "Storage Table Data Reader",
        "RW": "Storage Table Data Contributor"
    },
    "file": {
        "RO": "Storage File Data SMB Share Reader",
        "RW": "Storage File Data SMB Share Contributor"
    }
}

def process_account(az_spec, td_spec, lob_data):
    """Process spec data to convert to tfvars format"""
    output_data = {}
    
    # Basic Configuration
    is_hns_enabled = az_spec.get("isHnsEnabled", False)
    location = td_spec.get("location")
    
    output_data["identifier"] = td_spec.get("storageAccountIdentifier", "")
    output_data["sleep_time"] = "120s"
    output_data["location"] = location
    output_data["tags"] = az_spec.get("tagDefs", {})
    
    # Resource Group Naming
    if az_spec.get('namingConventionVersion', '') == 2.0:
        component = "adls" if is_hns_enabled else "asa"
        rg_suffix = az_spec.get("index", "<RESOURCE_GROUP_SUFFIX>")
        output_data["resource_group_suffix"] = rg_suffix
    else:
        output_data["resource_group_name"] = "<RESOURCE_GROUP_NAME>"
    
    # Storage Account Properties
    storage_account = {}
    sa_name = az_spec.get("storageAccountName", "")
    
    storage_account["account_name"] = sa_name
    storage_account["account_kind"] = az_spec.get("storageAccountKind", "StorageV2")
    
    # Parse account tier and replication type
    if az_spec.get("storageAccountType"):
        sa_type = az_spec.get("storageAccountType", "Standard_LRS")
        storage_account["account_tier"] = sa_type.split('_')[0]
        storage_account["account_rep_type"] = sa_type.split('_')[1]
    
    storage_account["access_tier"] = az_spec.get("accessTier", "Hot")
    
    # Feature Flags
    if is_hns_enabled:
        storage_account["is_hns_enabled"] = True
    
    if az_spec.get("isNfsV3Enabled", False):
        storage_account["nfsv3_enabled"] = True
    
    if az_spec.get("allowCrossTenantReplication", False):
        storage_account["cross_tenant_replication_enabled"] = True
    
    if az_spec.get("isInfraEncryptionEnabled", False):
        storage_account["infrastructure_encryption_enabled"] = True
    
    if az_spec.get("allowSharedKeyAccess", False):
        storage_account["shared_access_key_enabled"] = True
    
    # Blob Properties
    blob_settings = az_spec.get("settings", {})
    if blob_settings:
        storage_account["blob_properties"] = process_blob_properties(blob_settings)
    
    # CMK Encryption
    if not td_spec.get("isNonCMKStorageAccount", False):
        if td_spec.get("isFileStorageEnabled") or td_spec.get("isQueueStorageEnabled"):
            storage_account["is_queue_table_cmk_enabled"] = True
    
    # BYOK (Bring Your Own Key)
    if lob_data.get("keyvaultName") and lob_data.get("keyName"):
        storage_account["enable_byok"] = True
        output_data["sleep_time"] = "600s"
    
    # Unity Catalog
    if td_spec.get("unityCatalogAccessAuthorized", False):
        storage_account["unity_catalog_access_authorized"] = True
    
    # Additional Services
    if td_spec.get("isFileStorageEnabled"):
        storage_account["enable_fileshare"] = True
    
    if td_spec.get("isQueueStorageEnabled"):
        storage_account["enable_queue"] = True
    
    if td_spec.get("isTableStorageEnabled"):
        storage_account["enable_table"] = True
    
    output_data["storage_account"] = json.dumps(storage_account, indent=4)
    
    # Private Endpoints
    output_data["pep_subnets"] = json.dumps(process_pep(lob_data), indent=4)
    
    # Network Rules
    allowed_nw_rules = [
        rule['id'] for rule in lob_data.get('virtualNetworkRules', [])
        if rule['action'].lower() == "allow"
    ]
    
    if td_spec.get("directResourceAccess", []) or allowed_nw_rules:
        output_data["network_rules"] = json.dumps(
            process_network_rules(
                td_spec.get("directResourceAccess", []),
                allowed_nw_rules
            ),
            indent=4
        )
    
    # Event Subscriptions
    system_topic_name = az_spec.get("systemTopicName", "")
    if system_topic_name:
        output_data["system_topic_name"] = system_topic_name
        output_data["event_subscription"] = json.dumps(
            process_event_sub(az_spec.get("eventSubscription", [])),
            indent=4
        )
    
    # Policies
    if az_spec.get("inventoryPolicyRules", []):
        output_data["inventory_policy"] = json.dumps(
            process_inventory_policy(az_spec.get("inventoryPolicyRules", [])),
            indent=4
        )
    
    if az_spec.get("policyRules", []):
        output_data["management_policy"] = json.dumps(
            process_mgmt_policy(az_spec.get("policyRules", [])),
            indent=4
        )
    
    # IAM Permissions
    top_service_access = {}
    
    # Process legacy permissions
    if td_spec.get("permissions", {}):
        top_service_access["blob"] = copy.deepcopy(td_spec.get("permissions", {}))
    
    # Process top-level role assignments
    top_level_role_assignment = td_spec.get("topLevelRoleAssignment", {})
    for service, top_perms in top_level_role_assignment.items():
        for perm in top_perms:
            perm_name = perm.get("permission")
            if perm_name not in ["RO", "RW"]:
                continue
            
            logical_name = perm_name.lower()
            role_name = perm_map[service][perm_name]
            
            if top_service_access.get(service):
                top_service_access[service]["service_access"][logical_name] = {
                    "roles": [role_name]
                }
            else:
                top_service_access[service] = {
                    "service_access": {
                        logical_name: {"roles": [role_name]}
                    }
                }
    
    # ADLS-specific IAM
    if is_hns_enabled and td_spec.get("iamRoleAssignment", {}):
        top_service_access["adls"] = {
            "service_access": {
                "adls-fs": {"roles": ["ADLSFilesystemAccess"]}
            }
        }
    
    output_data["top_level_permissions"] = top_service_access
    
    # Data Services
    if not is_hns_enabled and az_spec.get("containerNames", []):
        output_data["containers"] = process_data_service(
            "blob",
            az_spec["containerNames"],
            td_spec.get("blobIamRoleAssignment", [])
        )
    
    if td_spec.get("isQueueStorageEnabled") and az_spec.get("queueNames", []):
        output_data["queues"] = process_data_service(
            "queue",
            az_spec["queueNames"],
            td_spec.get("queueIamRoleAssignment", [])
        )
    
    if td_spec.get("isTableStorageEnabled") and az_spec.get("tableNames", []):
        output_data["tables"] = process_data_service(
            "table",
            az_spec["tableNames"],
            td_spec.get("tableIamRoleAssignment", [])
        )
    
    return output_data

def process_blob_properties(settings):
    """Process blob-specific properties"""
    blob_props = {}
    
    if settings.get("deleteRetentionPolicy"):
        policy = settings["deleteRetentionPolicy"]
        blob_props["delete_retention_policy"] = {
            "enabled": policy.get("enabled", False),
            "days": policy.get("days", 7)
        }
    
    if settings.get("containerDeleteRetentionPolicy"):
        policy = settings["containerDeleteRetentionPolicy"]
        blob_props["container_delete_retention_policy"] = {
            "enabled": policy.get("enabled", False),
            "days": policy.get("days", 7)
        }
    
    if settings.get("changeFeed"):
        feed = settings["changeFeed"]
        blob_props["change_feed_enabled"] = feed.get("enabled", False)
        if feed.get("retentionInDays"):
            blob_props["change_feed_retention_in_days"] = feed["retentionInDays"]
    
    if settings.get("restorePolicy"):
        policy = settings["restorePolicy"]
        blob_props["restore_policy"] = {
            "enabled": policy.get("enabled", False),
            "days": policy.get("days", 7)
        }
    
    if settings.get("versioning"):
        blob_props["versioning_enabled"] = settings["versioning"].get("enabled", False)
    
    return blob_props

def process_pep(lob_data):
    """Process private endpoint configurations"""
    pep_config = {}
    
    if lob_data.get("privateEndpointVnet") and lob_data.get("privateEndpointSubnet"):
        pep_config = {
            "vnet_name": lob_data["privateEndpointVnet"],
            "subnet_name": lob_data["privateEndpointSubnet"]
        }
    
    return pep_config

def process_network_rules(direct_access, vnet_rules):
    """Process network access rules"""
    network_rules = {
        "default_action": "Deny",
        "bypass": ["AzureServices"],
        "ip_rules": [],
        "virtual_network_subnet_ids": []
    }
    
    # Add direct resource access IPs
    for access in direct_access:
        if access.get("ipAddressOrRange"):
            network_rules["ip_rules"].append(access["ipAddressOrRange"])
    
    # Add VNet rules
    network_rules["virtual_network_subnet_ids"].extend(vnet_rules)
    
    return network_rules

def process_data_service(service_type, names, iam_assignments):
    """Process data services (blob, queue, table)"""
    services = []
    
    for name in names:
        service_obj = {"name": name}
        
        # Find IAM assignments for this service
        service_iam = next(
            (item for item in iam_assignments if item.get(f"{service_type.lower()}Name") == name),
            None
        )
        
        if service_iam and service_iam.get("permissions"):
            service_obj["permissions"] = {}
            for perm in service_iam["permissions"]:
                perm_name = perm.get("permission")
                if perm_name in ["RO", "RW"]:
                    logical_name = perm_name.lower()
                    service_obj["permissions"][logical_name] = {
                        "roles": [perm_map[service_type][perm_name]]
                    }
        
        services.append(service_obj)
    
    return services
```

### Data Type Conversion

```python
def convert_to_terraform_format(data):
    """Convert Python dictionaries to Terraform-compatible format"""
    
    if isinstance(data, dict):
        # Convert to JSON with proper formatting
        return json.dumps(data, indent=2)
    elif isinstance(data, (list, tuple)):
        # Convert lists/tuples to JSON arrays
        return json.dumps(data, indent=2)
    elif isinstance(data, bool):
        # Convert to lowercase terraform bool
        return str(data).lower()
    elif isinstance(data, str):
        # Escape quotes in strings
        return json.dumps(data)
    else:
        return str(data)
```

---

## Step 4: Generate import.tf with Azure CLI Import Statements

### Purpose
Generate Terraform import blocks that use Azure CLI to import existing Azure resources into Terraform state.

### Import Statement Categories

```python
# Import statement descriptions
tf_import_desc = {
    "01_resource_group": "Import Resource Group",
    "02_storage_account": "Import Storage Account",
    "03_customer_managed_key": "Import Customer Managed Key Configuration",
    "04_pep": "Import Private Endpoints",
    "05_system_topic": "Import Event Grid System Topic",
    "06_event_subscription": "Import Event Grid Subscriptions",
    "07_inventory_policy": "Import Blob Inventory Policy",
    "08_management_policy": "Import Lifecycle Management Policy",
    "09_container": "Import Blob Containers",
    "09_queue": "Import Storage Queues",
    "09_table": "Import Storage Tables",
    "10_filesystems": "Import ADLS Gen2 Filesystems",
    "11_fs_paths": "Import ADLS Gen2 Paths",
    "12_uc_access": "Import Unity Catalog Managed Group and Role Assignment",
    "13_iam_top_level": "Import Top-Level AAD Groups and Role Assignments",
    "14_iam_srv_level": "Import Service-Level AAD Groups and Role Assignments",
    "15_iam_adls": "Import ADLS ACLs AAD Groups"
}
```

### Implementation

```python
from azure.identity import AzureCliCredential
from azure.mgmt.resource import ResourceManagementClient
import requests

# Azure Authentication
credential = AzureCliCredential()
mgmt_token = credential.get_token("https://management.azure.com/.default").token
graph_token = credential.get_token("https://graph.microsoft.com/.default").token

def get_sa_id(sa_name):
    """Get Storage Account resource ID using Azure CLI"""
    headers = {"Authorization": f"Bearer {mgmt_token}"}
    url = f"https://management.azure.com/subscriptions/{subscription_id}/providers/Microsoft.Storage/storageAccounts?api-version=2021-09-01"
    
    response = requests.get(url, headers=headers)
    if response.status_code == 200:
        storage_accounts = response.json().get("value", [])
        for sa in storage_accounts:
            if sa.get("name") == sa_name:
                return sa.get("id")
    return None

def generate_account_import(sa_name, rg_id, sa_id, az_spec, td_spec, lob_data):
    """Generate import statements for storage account and related resources"""
    global tf_import_cmds_sa
    
    # 1. Resource Group Import
    tf_import_cmds_sa["01_resource_group"] = {
        "description": tf_import_desc["01_resource_group"],
        "commands": [{
            "to": "module.lob-storage-account.module.storage-account.azurerm_resource_group.rg[0]",
            "id": rg_id
        }]
    }
    
    # 2. Storage Account Import
    tf_import_cmds_sa["02_storage_account"] = {
        "description": tf_import_desc["02_storage_account"],
        "commands": [{
            "to": "module.lob-storage-account.module.storage-account.azurerm_storage_account.sa",
            "id": sa_id
        }]
    }
    
    # 3. Customer Managed Key Import
    if lob_data.get("keyvaultName") and lob_data.get("keyName"):
        tf_import_cmds_sa["03_customer_managed_key"] = {
            "description": tf_import_desc["03_customer_managed_key"],
            "commands": [{
                "to": "module.lob-storage-account.module.storage-account.azurerm_storage_account_customer_managed_key.cmk[0]",
                "id": sa_id
            }]
        }
    
    # 4. Private Endpoints Import
    pep_cmds = []
    pep_services = ["blob"]
    
    is_hns_enabled = az_spec.get("isHnsEnabled", False)
    if is_hns_enabled:
        pep_services.append("dfs")
    
    if td_spec.get("isFileStorageEnabled"):
        pep_services.append("file")
    
    if td_spec.get("isQueueStorageEnabled"):
        pep_services.append("queue")
    
    if td_spec.get("isTableStorageEnabled"):
        pep_services.append("table")
    
    for service in pep_services:
        pep_name = f"pep-{sa_name}-{service}"
        pep_id = f"{sa_id}/privateEndpointConnections/{pep_name}"
        
        pep_cmds.append({
            "to": f"module.lob-storage-account.module.storage-account.azurerm_private_endpoint.pep[\"{service}\"]",
            "id": pep_id
        })
    
    if pep_cmds:
        tf_import_cmds_sa["04_pep"] = {
            "description": tf_import_desc["04_pep"],
            "commands": pep_cmds
        }
    
    # 5. Event Grid System Topic Import
    system_topic_name = az_spec.get("systemTopicName", "")
    if system_topic_name:
        system_topic_id = f"{rg_id}/providers/Microsoft.EventGrid/systemTopics/{system_topic_name}"
        
        tf_import_cmds_sa["05_system_topic"] = {
            "description": tf_import_desc["05_system_topic"],
            "commands": [{
                "to": "module.lob-storage-account.module.storage-account.azurerm_eventgrid_system_topic.system_topic[0]",
                "id": system_topic_id
            }]
        }
        
        # Event Subscriptions
        event_subs = az_spec.get("eventSubscription", [])
        if event_subs:
            sub_cmds = []
            for sub in event_subs:
                sub_name = sub.get("name", "")
                sub_id = f"{system_topic_id}/eventSubscriptions/{sub_name}"
                
                sub_cmds.append({
                    "to": f"module.lob-storage-account.module.storage-account.azurerm_eventgrid_event_subscription.event_sub[\"{sub_name}\"]",
                    "id": sub_id
                })
            
            tf_import_cmds_sa["06_event_subscription"] = {
                "description": tf_import_desc["06_event_subscription"],
                "commands": sub_cmds
            }
    
    # 6. Blob Inventory Policy Import
    if az_spec.get("inventoryPolicyRules", []):
        tf_import_cmds_sa["07_inventory_policy"] = {
            "description": tf_import_desc["07_inventory_policy"],
            "commands": [{
                "to": "module.lob-storage-account.module.storage-account.azurerm_storage_blob_inventory_policy.inventory[0]",
                "id": f"{sa_id}/inventoryPolicies/default"
            }]
        }
    
    # 7. Lifecycle Management Policy Import
    if az_spec.get("policyRules", []):
        tf_import_cmds_sa["08_management_policy"] = {
            "description": tf_import_desc["08_management_policy"],
            "commands": [{
                "to": "module.lob-storage-account.module.storage-account.azurerm_storage_management_policy.mgmt_policy[0]",
                "id": f"{sa_id}/managementPolicies/default"
            }]
        }
    
    # 8. Data Service Imports
    # Blob Containers
    if not is_hns_enabled and az_spec.get("containerNames", []):
        prepare_service_import(sa_name, "blob", "container", "cntrs", az_spec["containerNames"])
    
    # Queues
    if td_spec.get("isQueueStorageEnabled") and az_spec.get("queueNames", []):
        prepare_service_import(sa_name, "queue", "queue", "queues", az_spec["queueNames"])
    
    # Tables
    if td_spec.get("isTableStorageEnabled") and az_spec.get("tableNames", []):
        prepare_service_import(sa_name, "table", "table", "tables", az_spec["tableNames"])
    
    # 9. IAM Imports
    generate_iam_imports(sa_name, sa_id, td_spec, is_hns_enabled)

def prepare_service_import(sa_name, service_type, tf_resource, tf_name, name_list):
    """Generate import statements for data services"""
    service_cmds = []
    
    for obj_name in name_list:
        service_cmds.append({
            "to": f"module.lob-storage-account.module.storage-account.azurerm_storage_{tf_resource}.{tf_name}[\"{obj_name}\"]",
            "id": f"https://{sa_name}.{service_type}.core.windows.net/{obj_name}"
        })
    
    tf_import_cmds_sa[f"09_{tf_resource}"] = {
        "description": tf_import_desc[f"09_{tf_resource}"],
        "commands": service_cmds
    }

def generate_adls_import_cmds(sa_name, containers, sa_adls_acls_groups={}, is_sa=True):
    """Generate import statements for ADLS Gen2 filesystems and paths"""
    tf_import_fs_cmds = []
    tf_import_path_cmds = []
    tf_import_cmds = {}
    
    # Import filesystems
    for cntr in containers:
        fs_name = cntr["name"]
        fs_cmd_to_prefix = f"module.lob-storage-account.module.storage-account.module.storage_adls_fs_paths[\"{fs_name}\"]"
        
        if not is_sa:
            fs_cmd_to_prefix = f"module.lob-storage-adls.module.storage_adls_fs_paths[\"{fs_name}\"]"
        
        fs_cmd_id = f"https://{sa_name}.dfs.core.windows.net/{fs_name}"
        
        tf_import_fs_cmds.append({
            "to": f"{fs_cmd_to_prefix}.azurerm_storage_data_lake_gen2_filesystem.adls_fs",
            "id": fs_cmd_id
        })
        
        # Import ADLS paths
        for dir in cntr.get("adls_acls", {}).get("directory_acl", []):
            dir_name = dir["directory_path"]
            dir_level = len(dir_name.split('/'))
            
            tf_import_path_cmds.append({
                "to": f"{fs_cmd_to_prefix}.azurerm_storage_data_lake_gen2_path.adls_path_{dir_level}[\"{dir_name}\"]",
                "id": f"{fs_cmd_id}/{dir_name}"
            })
    
    tf_import_cmds["10_filesystems"] = {
        "description": tf_import_desc["10_filesystems"],
        "commands": tf_import_fs_cmds
    }
    
    if tf_import_path_cmds:
        tf_import_cmds["11_fs_paths"] = {
            "description": tf_import_desc["11_fs_paths"],
            "commands": tf_import_path_cmds
        }
    
    # Import ADLS AAD Groups
    if sa_adls_acls_groups:
        tf_aad_cmds = []
        search_str = f"AZ_ADLS_{malcode.upper()}_{sa_name}_"
        aad_search_result = search_aad_groups_startswith(search_str)
        
        for group_name, data in sa_adls_acls_groups.items():
            logical_name = data["logical_name"]
            group_data = aad_search_result.get(group_name, {})
            group_id = group_data.get("group_id", "")
            
            if group_id:
                tf_aad_cmds.append({
                    "to": f"module.lob-storage-account.module.storage-account.module.core_iam_service_provider_top_level[\"adls\"].azuread_group.azuread_group[\"{logical_name}\"]",
                    "id": f"/groups/{group_id}",
                    "comment": f"# EDP-XL group name: {group_name}"
                })
            else:
                print(f"WARN: ADLS AAD group: {group_name} not found, skipping import...")
        
        if tf_aad_cmds:
            tf_import_cmds["15_iam_adls"] = {
                "description": tf_import_desc["15_iam_adls"],
                "commands": tf_aad_cmds
            }
    
    return tf_import_cmds

def search_aad_groups_startswith(search_prefix):
    """Search Azure AD groups by name prefix"""
    headers = {"Authorization": f"Bearer {graph_token}"}
    url = f"https://graph.microsoft.com/v1.0/groups?$filter=startswith(displayName,'{search_prefix}')"
    
    response = requests.get(url, headers=headers)
    groups = {}
    
    if response.status_code == 200:
        for group in response.json().get("value", []):
            groups[group["displayName"]] = {
                "group_id": group["id"],
                "group_name": group["displayName"]
            }
    
    return groups

def get_role_assignment_id(resource_id, principal_id, principal_name, service=None, obj_name=None):
    """Get role assignment ID for a resource"""
    headers = {"Authorization": f"Bearer {mgmt_token}"}
    
    scope = resource_id
    if service and obj_name:
        scope = f"{resource_id}/{service}/{obj_name}"
    
    url = f"https://management.azure.com{scope}/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&$filter=principalId eq '{principal_id}'"
    
    response = requests.get(url, headers=headers)
    if response.status_code == 200:
        assignments = response.json().get("value", [])
        if assignments:
            return assignments[0].get("id")
    
    return f"{scope}/providers/Microsoft.Authorization/roleAssignments/<ROLE_ASSIGNMENT_ID>"

def generate_iam_imports(sa_name, sa_id, td_spec, is_hns_enabled):
    """Generate IAM-related import statements"""
    
    # Top-level IAM
    top_level_assignments = td_spec.get("topLevelRoleAssignment", {})
    for service, perms in top_level_assignments.items():
        search_str = f"AZ_{service.upper()}_SVC_{malcode}_{sa_name}_"
        aad_result = search_aad_groups_startswith(search_str)
        
        cmds = prepare_iam_rbac_import(
            sa_name, aad_result, search_str, service,
            perms, top_level=True
        )
        
        if cmds:
            if tf_import_cmds_sa.get("13_iam_top_level"):
                tf_import_cmds_sa["13_iam_top_level"]["commands"].extend(cmds)
            else:
                tf_import_cmds_sa["13_iam_top_level"] = {
                    "description": tf_import_desc["13_iam_top_level"],
                    "commands": cmds
                }
    
    # Service-level IAM
    blob_iam = td_spec.get("blobIamRoleAssignment", [])
    for cntr_iam in blob_iam:
        cntr_name = cntr_iam.get("containerName", "")
        perms = cntr_iam.get("permissions", [])
        
        search_str = f"AZ_BLBCN_SVC_{malcode}_{sa_name}_{cntr_name}_"
        aad_result = search_aad_groups_startswith(search_str)
        
        cmds = prepare_iam_rbac_import(
            sa_name, aad_result, search_str, "blob",
            perms, object_name=cntr_name, top_level=False
        )
        
        if cmds:
            if tf_import_cmds_sa.get("14_iam_srv_level"):
                tf_import_cmds_sa["14_iam_srv_level"]["commands"].extend(cmds)
            else:
                tf_import_cmds_sa["14_iam_srv_level"] = {
                    "description": tf_import_desc["14_iam_srv_level"],
                    "commands": cmds
                }

def prepare_iam_rbac_import(sa_name, aad_search_result, search_str, service_type,
                            permissions, object_name=None, top_level=False):
    """Prepare IAM RBAC import statements"""
    cmds = []
    
    if not aad_search_result:
        return []
    
    for perm in permissions:
        logical_name = perm.get("permission")
        if logical_name not in ["RO", "RW"]:
            continue
        
        group_desc = f"{search_str}{logical_name}"
        logical_name = logical_name.lower()
        
        group_data = aad_search_result.get(group_desc, {})
        group_id = group_data.get("group_id", "")
        group_name = group_data.get("group_name", "")
        
        if not group_id:
            continue
        
        ra_id = get_role_assignment_id(
            sa_id, group_id, group_name,
            service=service_type, obj_name=object_name
        )
        
        if top_level:
            module_path = f"module.lob-storage-account.module.storage-account.module.core_iam_service_provider_top_level[\"{service_type}\"]"
        else:
            module_path = f"module.lob-storage-account.module.storage-account.module.core_iam_service_provider_srv_level[\"{sa_name}_{object_name}\"]"
        
        cmds.extend([
            {
                "to": f"{module_path}.azuread_group.azuread_group[\"{logical_name}\"]",
                "id": f"/groups/{group_id}",
                "comment": f"# EDP-XL group name: {group_name}"
            },
            {
                "to": f"{module_path}.azurerm_role_assignment.role_assignment[\"{logical_name}\"]",
                "id": ra_id
            }
        ])
    
    return cmds
```

### Import Block Format

The generated import.tf file uses Terraform's `import` block syntax:

```terraform
import {
  to = module.path.to.resource["key"]
  id = "/subscriptions/xxx/resourceGroups/xxx/providers/Microsoft.Storage/storageAccounts/xxx"
}
```

---

## Complete Workflow Execution

### Orchestration Script: convert_spec_to_tfvars_caller.sh

```bash
#!/usr/bin/env bash

# Azure Service Import Workflow Orchestrator
# Purpose: Convert Azure service specs to Terraform configurations with import statements

if [[ $# -lt 1 ]]; then
    echo -e "\nUsage: $0 <spec_repo_name> [environment]"
    echo -e "\t- spec_repo_name: Repository name containing spec files"
    echo -e "\t- environment: englab, dev, non-prod, prod (default: englab)"
    echo -e "Example: $0 my-azure-service-repo englab"
    exit 1
fi

cd $(dirname $0)
SCRIPT_DIR=$(pwd)
DATE=$(date +%Y%m%d)
REPO_DIR="./repos"
TFVAR_BASE_DIR="service_spec_to_tfvars_${DATE}"
SERVICE="Storage"
PYTHON_SCRIPT="convert_spec_to_tfvars.py"
LOG_DIR="${SCRIPT_DIR}/logs"

repo_name=$1
environment=${2:-"englab"}

echo "=============================================================================="
echo "*** AZURE SERVICE SPEC TO TERRAFORM CONVERSION ***"
echo "Repository: ${repo_name}"
echo "Environment: ${environment}"
echo "=============================================================================="

# Validate prerequisites
echo "INFO: Validating prerequisites..."
mkdir -p ${LOG_DIR}
mkdir -p ${REPO_DIR}

# Check if azure-lob-apps repo exists
if [[ ! -d "./azure-lob-apps" ]]; then
    echo "ERROR: azure-lob-apps repository not found"
    echo "Please clone: git clone https://code.td.com/scm/ade/azure-lob-apps.git"
    exit 1
fi

# Check if target repo exists
if [[ ! -d "${REPO_DIR}/${repo_name}" ]]; then
    echo "ERROR: Repository ${REPO_DIR}/${repo_name} not found"
    echo "Please clone the repository to ${REPO_DIR}/ before running"
    exit 1
fi

# Check for spec files
spec_count=$(grep -irEl --include="*.yml" "componentName:[[:space:]]*${SERVICE}" \
             ${REPO_DIR}/${repo_name} 2>/dev/null | wc -l)

if [[ "${spec_count}" == "0" ]]; then
    echo "WARN: No ${SERVICE} spec files found in ${REPO_DIR}/${repo_name}"
    exit 0
fi

echo "INFO: Found ${spec_count} ${SERVICE} spec file(s)"

# Create spec list file
spec_list_file="${REPO_DIR}/${environment}_${repo_name}_spec_list_${DATE}.txt"
echo "INFO: Generating spec list file: ${spec_list_file}"

> ${spec_list_file}

# Find all spec files and create input list
while IFS= read -r spec_file; do
    # Extract service name from spec file
    service_name=$(grep -E "storageAccountName:|serviceName:" "${spec_file}" | \
                   head -1 | awk '{print $2}' | tr -d '"')
    
    if [[ -n "${service_name}" ]]; then
        echo "${service_name}:${spec_file}" >> ${spec_list_file}
    fi
done < <(find ${REPO_DIR}/${repo_name}/${environment} -name "*.yml" -type f | sort)

# Sort spec list by service name
sort -o ${spec_list_file} ${spec_list_file}

echo "INFO: Spec list file created with $(wc -l < ${spec_list_file}) entries"

# Run Python conversion script
log_file="${LOG_DIR}/${environment}_${repo_name}_conversion_${DATE}.log"
echo "INFO: Starting conversion process..."
echo "INFO: Log file: ${log_file}"

python3 ${PYTHON_SCRIPT} \
    "${spec_list_file}" \
    "${environment}" \
    "${repo_name}" \
    2>&1 | tee "${log_file}"

# Check conversion status
if [[ ${PIPESTATUS[0]} -eq 0 ]]; then
    echo "SUCCESS: Conversion completed"
    
    # Count generated files
    tfvars_count=$(find ${REPO_DIR}/${repo_name}/${TFVAR_BASE_DIR} -name "*.tfvars" 2>/dev/null | wc -l)
    import_count=$(find ${REPO_DIR}/${repo_name}/${TFVAR_BASE_DIR} -name "*IMPORT.tf" 2>/dev/null | wc -l)
    
    echo "=============================================================================="
    echo "*** CONVERSION SUMMARY ***"
    echo "Generated TFVARS files: ${tfvars_count}"
    echo "Generated IMPORT files: ${import_count}"
    echo "Output directory: ${REPO_DIR}/${repo_name}/${TFVAR_BASE_DIR}"
    echo "Log file: ${log_file}"
    echo "=============================================================================="
else
    echo "ERROR: Conversion failed. Check log file: ${log_file}"
    exit 1
fi

# Validation
echo "INFO: Validating generated files..."
validation_errors=0

for tfvars_file in $(find ${REPO_DIR}/${repo_name}/${TFVAR_BASE_DIR} -name "*.tfvars"); do
    # Basic syntax validation
    if ! grep -q "location" "${tfvars_file}"; then
        echo "WARN: ${tfvars_file} missing 'location' variable"
        ((validation_errors++))
    fi
    
    if ! grep -q "storage_account" "${tfvars_file}"; then
        echo "WARN: ${tfvars_file} missing 'storage_account' variable"
        ((validation_errors++))
    fi
done

if [[ ${validation_errors} -gt 0 ]]; then
    echo "WARN: ${validation_errors} validation warnings found"
    echo "Please review generated files before applying"
fi

echo "INFO: Conversion workflow completed"
```

### Main Entry Point

```bash
# Execute the workflow
./convert_spec_to_tfvars_caller.sh my-service-repo englab

# Or with Terraform wrapper
terraform init
terraform plan
terraform apply -auto-approve
```

---

## Best Practices & Guidelines

### 1. Pre-Conversion Checklist

- [ ] BitBucket repository cloned to `./repos/<repo-name>`
- [ ] `azure-lob-apps` repository cloned
- [ ] Azure CLI authenticated (`az login`)
- [ ] Python dependencies installed
- [ ] Terraform installed (>= 1.0)

### 2. Execution Guidelines

1. **Always review generated files** before applying
2. **Validate import statements** against actual Azure resources
3. **Check for duplicate resources** in import.tf
4. **Verify IAM group names** match Azure AD groups
5. **Test in non-production** environment first

### 3. Common Issues & Solutions

| Issue | Solution |
|-------|----------|
| Resource not found | Verify Azure CLI authentication and subscription |
| Duplicate import statements | Check if resource already in Terraform state |
| AAD group not found | Verify group naming convention and existence |
| Import ID format error | Check Azure resource ID format in import.tf |
| Permission denied | Ensure proper Azure RBAC permissions |

### 4. Validation Commands

```bash
# Validate generated tfvars syntax
terraform validate

# Check import plan (dry-run)
terraform plan -generate-config-out=imported.tf

# List resources to import
grep "^import {" import.tf | wc -l

# Verify Azure resources exist
az storage account show --name <sa-name> --resource-group <rg-name>
```

### 5. Post-Conversion Steps

1. Review generated `terraform.tfvars` files
2. Review generated `import.tf` files
3. Update any `<PLACEHOLDER>` values
4. Run `terraform plan` to verify
5. Execute imports: `terraform apply`
6. Verify state: `terraform state list`
7. Remove `import.tf` after successful import
8. Commit changes to repository

---

## Example Usage

### Complete Example Workflow

```bash
# 1. Setup workspace
git clone https://code.td.com/scm/ade/azure-lob-apps.git
mkdir -p repos
git clone https://bitbucket.org/myorg/my-azure-service-specs.git repos/my-service

# 2. Authenticate with Azure
az login
az account set --subscription "<subscription-id>"

# 3. Run conversion
./convert_spec_to_tfvars_caller.sh my-service englab

# 4. Review generated files
cd repos/my-service/service_spec_to_tfvars_20260205/englab
ls -la

# Output:
# sa-mystorageaccount/
#   ├── sa-mystorageaccount.tfvars
#   └── sa-mystorageaccount-IMPORT.tf

# 5. Create Terraform composition
cat > main.tf <<'EOF'
module "lob-storage-account" {
  source = "git::https://code.td.com/terraform/azure-storage-module.git?ref=v1.0.0"
  
  # Load variables from generated tfvars
  location                    = var.location
  resource_group_name         = var.resource_group_name
  storage_account            = var.storage_account
  top_level_permissions      = var.top_level_permissions
  containers                 = var.containers
  network_rules              = var.network_rules
  pep_subnets               = var.pep_subnets
  tags                       = var.tags
}
EOF

# 6. Initialize and plan
terraform init
terraform plan -var-file="sa-mystorageaccount/sa-mystorageaccount.tfvars"

# 7. Import resources
cp sa-mystorageaccount/sa-mystorageaccount-IMPORT.tf ./
terraform plan -generate-config-out=imported-resources.tf

# 8. Apply
terraform apply -var-file="sa-mystorageaccount/sa-mystorageaccount.tfvars"

# 9. Clean up import file
rm sa-mystorageaccount-IMPORT.tf

# 10. Verify state
terraform state list
```

---

## Terraform Module Reference

### Directory Structure

```
terraform-azure-storage-module/
├── main.tf                    # Main module configuration
├── variables.tf               # Input variables
├── outputs.tf                 # Output values
├── versions.tf                # Provider versions
├── README.md                  # Documentation
├── examples/
│   ├── basic/                # Basic usage example
│   ├── adls/                 # ADLS Gen2 example
│   └── complete/             # Complete example
└── modules/
    ├── storage-account/      # Storage account submodule
    ├── private-endpoint/     # Private endpoint submodule
    ├── iam/                  # IAM submodule
    └── adls-filesystem/      # ADLS filesystem submodule
```

---

## Troubleshooting

### Debug Mode

```bash
# Enable debug logging
export TF_LOG=DEBUG
export AZURE_CLI_DEBUG=1

# Run with verbose output
./convert_spec_to_tfvars_caller.sh my-service englab 2>&1 | tee debug.log
```

### Common Error Messages

```bash
# Error: Resource already exists in state
# Solution: Remove from state or skip import
terraform state rm 'module.lob-storage-account.azurerm_storage_account.sa'

# Error: Invalid Azure resource ID
# Solution: Verify resource exists and ID format
az resource show --ids "<resource-id>"

# Error: Authentication failed
# Solution: Re-authenticate with Azure CLI
az logout && az login
```

---

## Copilot AI Agent Instructions

### Agent Capabilities

When working with this workflow, Copilot should:

1. **Understand Spec Schema**: Parse and validate YAML spec files
2. **Generate Templates**: Create Jinja2 templates for Terraform files
3. **Convert Data Types**: Transform YAML to Terraform-compatible format
4. **Generate Import Statements**: Create import blocks with Azure CLI resource IDs
5. **Validate Outputs**: Check generated files for completeness and correctness

### Sample Prompts

**For Copilot:**
- "Parse this Azure Storage spec file and generate terraform.tfvars"
- "Create import statements for this storage account and its containers"
- "Generate a Jinja2 template for ADLS Gen2 permissions"
- "Convert this IAM role assignment to Terraform format"
- "Validate this import.tf file against Azure resources"

### Expected Behavior

Copilot should:
- ✅ Auto-detect resource types from spec files
- ✅ Generate correct Azure resource IDs
- ✅ Handle both ADLS and non-ADLS storage accounts
- ✅ Create proper IAM group mappings
- ✅ Generate complete and valid Terraform syntax
- ✅ Provide validation and error checking

---

## Additional Resources

### Documentation
- [Azure Storage Account Module User Guide](https://collaborate.td.com/display/APPSERV/EDP-GT+Azure+Storage+Account+User+Guide)
- [Terraform Import Documentation](https://www.terraform.io/docs/cli/import/index.html)
- [Azure Storage REST API](https://docs.microsoft.com/en-us/rest/api/storageservices/)

### Related Tools
- [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/)
- [Terraform](https://www.terraform.io/)
- [Jinja2](https://jinja.palletsprojects.com/)

---

## Changelog

| Version | Date | Changes |
|---------|------|---------|
| 1.0.0 | 2026-02-05 | Initial comprehensive documentation |

---

**Generated by:** EDP-GT Terraform Automation Team  
**Last Updated:** 2026-02-05  
**Maintained by:** Platform Engineering
