#!/usr/bin/python3
import json
import yaml
import sys
import os
from sqldbops import AZSQLDBOps
from azure.identity import DefaultAzureCredential

# Load from env
user_group_permissions = json.loads(os.environ['user_group_permissions'])
service_group_permissions = json.loads(os.environ['service_group_permissions'])
managed_groups_role_assignments = json.loads(os.environ['managed_groups_role_assignments'])
required_groups_role_assignments = json.loads(os.environ['required_groups_role_assignments'])
environment = os.environ['environment'].lower()
malcode = os.environ['malcode'].lower()
server_name = os.environ['server_name']
db_name = os.environ['db_name']
terraform_client_id = os.environ['terraform_client_id']
roles_mapping_file = os.environ['roles_mapping_file']
server_roles_mapping_file = os.environ['server_roles_mapping_file']
schemas            = json.loads(os.environ.get('schemas', []))

# credential to connect to SQL server
credential = DefaultAzureCredential(managed_identity_client_id=terraform_client_id)

def main():
    print(f"SQL Roles and Permissions updates for SQL server: {server_name} -  database: {db_name}")

    server_roles = {}
    rolename_roles = {}

    try:
        with open(roles_mapping_file) as f:
            rolename_roles = yaml.safe_load(f)
    except Exception as ex:
        print(f"ERROR: Loading role_mapping.yml - {ex}")
        sys.exit(5)

    try:
        with open(server_roles_mapping_file) as f:
            server_roles = yaml.safe_load(f)
    except Exception as ex:
        print(f"ERROR: Loading server_role_mapping.yml - {ex}")
        sys.exit(5)

    sql_deployment = AZSQLDBOps(server_name, db_name, credential)
    server_deployment = AZSQLDBOps(server_name, 'master', credential)

    # add custom schemas
    sql_deployment.deploy_schemas(schemas)

    # existing_groups = {group_name1: [role1, role2, role3], group_name2: [role4]}
    existing_groups = sql_deployment.get_existing_external_groups()
    server_existing_groups = server_deployment.get_existing_external_groups()

    print(f"User Group Permissions: {user_group_permissions}")
    print(f"Service Group Permissions: {service_group_permissions}")
    print(f"Managed Group Assignments: {managed_groups_role_assignments}")
    print(f"Required Group Assignments: {required_groups_role_assignments}")
    all_groups = []
    all_groups.extend(user_group_permissions)
    all_groups.extend(service_group_permissions)

    for key, value in managed_groups_role_assignments.items():
        if value['role_name'] != 'asql-base-autoadmin':
            all_groups.append(value)

    for key, value in required_groups_role_assignments.items():
        if value['role_name'] != 'asql-base-autoadmin':
            all_groups.append(value)

    print("All combined groups:")
    print(json.dumps(all_groups, indent=2))

    for group in all_groups:
        print(f"Processing group - {group['group_name']}")
        username = group['group_name']
        obj_id = group['group_object_id']
        role_name = group['role_name']
        sql_deployment.create_contained_database_user(username, obj_id)
        
        # Handle custom access first
        if 'custom_access' in group and group['custom_access'] and not group['custom_access']=='None':
            custom_access_roles = group['custom_access'].get('roles',[])
            for crole in custom_access_roles:
                sql_deployment.grant_db_role(username, crole)
                # user dbrole is added, remove from existing list
                if username in existing_groups:
                    if role in existing_groups[username]:
                        existing_groups[username].remove(role)
            
            custom_access_perms = []
            perms_obj = group['custom_access'].get('permissions',[])
            for po in perms_obj:
                perm = po.get('permission',None)
                securables = po.get('securables', [])
                if not securables:
                    securables = []
                objs  = po.get('objects', [])
                if not objs:
                    objs = []
                if len(securables)==0 and len(objs)==0:
                    custom_access_perms.append(perm)
                else:
                    for s in securables:
                        custom_access_perms.append(f"{perm} ANY {s}")
                    for o in objs:
                        custom_access_perms.append(f"{perm} ON {o}")
            sql_deployment.grant_db_permissions_to_user(username, custom_access_perms)
            continue
        
        # pre-defined access from role mapping file next
        roles = rolename_roles.get(role_name, {}).get('roles',[])
        for role in roles:
            print(f"Adding role {role} to contained user {username}")
            sql_deployment.grant_db_role(username, role)
            # user dbrole is added, remove from existing list
            if username in existing_groups:
                if role in existing_groups[username]:
                    existing_groups[username].remove(role)
        
        permissions = rolename_roles.get(role_name, {}).get('permissions',[])
        if len(permissions) > 0:
            print(f"Adding permissions {permissions} to contained user {username}")
            sql_deployment.grant_db_permissions_to_user(username, permissions)
        
        # # server roles
        # only for asql-base-dba, add to master
        if role_name in ['asql-base-dba']:
            server_deployment.create_contained_database_user(username, obj_id)
            srv_roles = server_roles.get(role_name, {}).get('roles',[])
            for role in srv_roles:
                print(f"Adding server role {role} to contained user {username}")
                server_deployment.grant_db_role(username, role)
                # user dbrole is added, remove from existing list
                if username in server_existing_groups:
                    if role in server_existing_groups[username]:
                        server_existing_groups[username].remove(role)
    
    # remove any groups that are not configured above:
    for group in existing_groups.keys():
        for role in existing_groups[group]:
            sql_deployment.revoke_db_role(group, role)
    
    for group in server_existing_groups.keys():
        for role in server_existing_groups[group]:
            server_deployment.revoke_db_role(group, role)
    

    # At the end of everything, close the connection
    sql_deployment.close_db_conn()
    server_deployment.close_db_conn()


if __name__ == '__main__':
    main()
    
    