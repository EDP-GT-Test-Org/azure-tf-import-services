#!/usr/bin/python3
import pyodbc, struct
import binascii

class AZSQLDBOps:
    def __init__(self, sql_server_name, database_name, credential) -> None:
        self.sql_server_name = sql_server_name
        self.database_name = database_name
        self.credential = credential
        self.jdbcConn = self.connect_db()
        self.jdbcConn.autocommit = True
        self.dbconn = self.jdbcConn.cursor()

    
    def connect_db(self):
        token_bytes =  self.credential.get_token("https://database.windows.net/.default").token.encode("UTF-16-LE")
        token_struct = struct.pack(f'<I{len(token_bytes)}s', len(token_bytes), token_bytes)
        #print(token_struct)
        connection_string = ('Driver={ODBC Driver 18 for SQL Server};Server=tcp:%s,1433;'
                     'Database=%s;Encrypt=yes;TrustServerCertificate=no;Connection Timeout=180;'
                     % (self.sql_server_name, self.database_name))
        print(f"Connection String: {connection_string}")
        SQL_COPT_SS_ACCESS_TOKEN = 1256
        return pyodbc.connect(connection_string, attrs_before={SQL_COPT_SS_ACCESS_TOKEN: token_struct})
    
    
    def remove_contained_database_user(self, user_name):
        """Execute the T-SQL to remove the Azure contained database user for the ad group"""
        print(f"Check and remove the sql database contained user account for AD group {user_name} in azure sql database {self.sql_server_name}/{self.database_name} ")
        cursor = self.dbconn
        # check if the database contained user account existed in the azure sql db or not
        if self._verify_db_user_account(cursor,
                        "select name from sys.database_principals where name='{}'".format(user_name)):
            print(f"Will remove the sql database contained user account {user_name} in azure sql database {self.sql_server_name}/{self.database_name} ")
            # remove the db user account linked with the AD group
            sqlStmt = "DROP USER [{}];".format(user_name)
            cursor.execute(sqlStmt)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()
            print(f"Done to remove the sql database contained user account {user_name} in azure sql database {self.sql_server_name}/{self.database_name} ")
        else:
            print(f"The sql database contained user account {user_name} is not existed in azure sql database {self.sql_server_name}/{self.database_name} ")

    def create_contained_database_user(self, user_name, object_id):
        """Create the Azure AD based contained database user"""
        try:
            self._create_contained_database_user(user_name, object_id, self.database_name, self.sql_server_name)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()
        except Exception as e:
            print("Meet error when add AD group %s to the azure database %s: %s" % (user_name, self.database_name, e), exc_info=True)
            self.jdbcConn.rollback()
            raise(e)
    
    def _create_contained_database_user(self, user_name, object_id, database_name, sql_server_name):
        """Execute the T-SQL to Create the Azure contained database user for the ad group"""
        print('will create sql database contained user account %s linked to AD group %s at sql database %s@%s' % (user_name, object_id, database_name, sql_server_name))
        # To create an Azure AD based contained database user (other than the server administrator that owns the database),
        # we must connect to the database with an Azure AD identity (Sql server Active Directory Admin group)
        cursor = self.dbconn

        # got the sid of the AD group object id in azure sql database
        sqlStmt = "DECLARE @mysid uniqueidentifier = cast('%s' as uniqueidentifier); select cast(@mysid as varbinary(max));" %  object_id
        cursor.execute(sqlStmt)
        rs = (cursor.fetchall()[0])[0]
        hexList = []
        for i, v in enumerate(rs):
            if v < 0:
                hexList.append(v+256)
            else:
                hexList.append(v)
        print(hexList)
        sid = binascii.hexlify(bytearray(hexList)).decode("utf-8")
        print('got the sid of the AD group {} in azure sql database: {} '.format(user_name, sid))

        # check if the database contained user account has been added with the correct AD group object
        if self._verify_db_user_account(cursor,
                        "select name from sys.database_principals where name='%s' and SID = 0x%s" % (user_name, sid)):
            print( "The Azure sql database contained user account for AD group %s has already been created." % user_name)

        else:
            if self._verify_db_user_account(cursor,
                            "select name from sys.database_principals where name='%s' " % user_name):
                print( "Found an Azure sql database contained user account for AD group {} existed with wrong sid.".format(user_name))
                # update the sid of the AD group object id in azure sql database
                sqlStmt = "DROP USER [{}]".format(user_name)
                cursor.execute(sqlStmt)
                print( "Dropped the database contained user account for AD group {} with wrong sid, then we will recrate it again with the correct sid {}.".format(user_name, sid))

            # create db user account for the AD group
            sqlStmt = "CREATE USER [%s] WITH SID = 0x%s, TYPE = X;" % (user_name,  sid)
            cursor.execute(sqlStmt)
            print("Created the Azure sql database contained user account for AD group %s on Azure sql database %s" % (user_name, database_name))

    
    def _verify_db_user_account(self, cursor, sqlstr, *args):
        cursor.execute(sqlstr, *args)
        row = cursor.fetchone()
        if row and row[0]:
            return True
        else:
            return False

    def get_existing_external_groups(self):
        cursor = self.dbconn
        sqlStmt = "select u.name as 'LOGIN', u2.name as 'ROLE' from sys.database_role_members r, sys.database_principals u, sys.database_principals u2 where r.member_principal_id=u.principal_id and r.role_principal_id=u2.principal_id and u.type_desc='EXTERNAL_GROUP'"
        cursor.execute(sqlStmt)
        rows = cursor.fetchall()
        print("Getting All Existing Groups and Roles...")
        existing_groups = {}
        for row in rows:
            login = row[0]
            role = row[1]
            if 'AZ_SQL_L3_CLOUD' in login:
                continue
            if login in existing_groups:
                existing_groups[login].append(role)
            else:
                existing_groups[login] = [role]
        print(f"Existing Groups and Roles: {existing_groups}")
        return existing_groups

    
    def add_db_role(self, db_role, permissions):
        """Add a database-level role with permission [] in new deployed azure sql database"""
        print("Start to check and create db role {} with permissions {} on azure sql database {}/{} ......"
                        .format(db_role, permissions, self.sql_server_name, self.database_name))
        cursor = self.dbconn

        # check and create the db role if not existed
        if self._verify_db_user_account(cursor,
                        "select pr.name, pr.type_desc "
                        "from sys.database_principals pr "
                        "where pr.name='%s' and pr.Type='R' " % db_role):
            print("The database role {} has aleady been existed.".format(db_role))
        else:
            print("The database role {} will be created.".format(db_role))
            # create the db role if not existed
            cursor.execute("CREATE ROLE %s" % db_role)
            # check if permissions already been granted to the db role
            for permission in permissions:
                print("The permission {} will be granted to db role {}.".format(permission, db_role))
                # grant the permission to the db role
                cursor.execute("GRANT %s TO [%s] " % (permission, db_role))
            # commit the changes before done
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()

        print("Done to create db role {} with permissions {} on azure sql database {}/{}."
                        .format(db_role, permissions, self.sql_server_name, self.database_name))

    
    def grant_server_role(self, group_name, db_role):
        """Check and grant db_role to a database contained user account
        """
        cursor = self.dbconn
        # check and grant the db ROLE
        if self._verify_db_user_account(cursor,
                        "select u.name as 'LOGIN', u2.name as 'ROLE' "
                        "from sys.database_role_members r, sys.database_principals u, sys.database_principals u2 "
                        "where r.member_principal_id=u.principal_id and r.role_principal_id=u2.principal_id "
                        "and u.name='%s' and u2.name='%s'" % (group_name, db_role)):
            print("The Azure Sql database user account %s has already been added to role %s." % (group_name, db_role))
        else:
            print("The Azure Sql database user account %s will been added to role %s now." % (group_name, db_role))
            # add it to the db role member
            sqlStmt = f'ALTER ROLE ##{db_role}## ADD MEMBER [{group_name}];'
            print("T-SQL: " + sqlStmt)
            cursor.execute(sqlStmt)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()

        print("Done to grant db role {} to {} on azure sql database {}/{}.".format(db_role, group_name, self.sql_server_name, self.database_name))

    def grant_db_role(self, group_name, db_role):
        """Check and grant db_role to a database contained user account
        """
        cursor = self.dbconn
        # check and grant the db ROLE
        if self._verify_db_user_account(cursor,
                        "select u.name as 'LOGIN', u2.name as 'ROLE' "
                        "from sys.database_role_members r, sys.database_principals u, sys.database_principals u2 "
                        "where r.member_principal_id=u.principal_id and r.role_principal_id=u2.principal_id "
                        "and u.name='%s' and u2.name='%s'" % (group_name, db_role)):
            print("The Azure Sql database user account %s has already been added to role %s." % (group_name, db_role))
        else:
            print("The Azure Sql database user account %s will been added to role %s now." % (group_name, db_role))
            # add it to the db role member
            sqlStmt = f'ALTER ROLE {db_role} ADD MEMBER [{group_name}];'
            print("T-SQL: " + sqlStmt)
            cursor.execute(sqlStmt)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()

        print("Done to grant db role {} to {} on azure sql database {}/{}.".format(db_role, group_name, self.sql_server_name, self.database_name))

    def revoke_db_role(self, group_name, db_role):
        """Check and revoke db_role to a database contained user account
        """
        cursor = self.dbconn
        # check and grant the db ROLE
        if self._verify_db_user_account(cursor,
                        "select u.name as 'LOGIN', u2.name as 'ROLE' "
                        "from sys.database_role_members r, sys.database_principals u, sys.database_principals u2 "
                        "where r.member_principal_id=u.principal_id and r.role_principal_id=u2.principal_id "
                        "and u.name='%s' and u2.name='%s'" % (group_name, db_role)):
            print(f"The Azure Sql database user account {group_name} will be revoked from role {db_role}.")
            # remove it from the db role member
            sqlStmt = f'ALTER ROLE {db_role} DROP MEMBER [{group_name}];'
            print("T-SQL: " + sqlStmt)
            cursor.execute(sqlStmt)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()
        else:
            print(f"The Azure Sql database user account {group_name} has already been revoked from role {db_role}.")

        print(f"Done to revoke db role {db_role} from {group_name}")
    
    def grant_db_permissions_to_user(self, user_name, permissions):
        """check and add some db permissions to an azure sql database contained user account"""
        print(f"Check and add db permissions {permissions} to db contained user {user_name} in Azure sql database {self.sql_server_name}/{self.database_name}.")
        cursor = self.dbconn

        # check if permissions already been granted to the db contained user
        for permission in permissions:
            print(f"Azure Sql database user account {user_name} will be added {permission} permissions now.")
            # grant the permission to the db user
            sqlStmt = "GRANT {} TO [{}]".format(permission, user_name)
            print("T-SQL: " + sqlStmt)
            cursor.execute(sqlStmt)

        # commit the changes before done
        if not self.jdbcConn.autocommit:
            self.jdbcConn.commit()
        print(f"Done to add db permissions {permissions} to db contained user {user_name} in Azure sql database {self.sql_server_name}/{self.database_name}.")
    
    def add_db_owner(self, name, obj_id):
        self.create_contained_database_user(name, obj_id)
        self.grant_db_role(name, 'db_owner')
        print("Check and added a db account {} with db_owner role for DBA in database {}/{}.".format(name, self.sql_server_name, self.database_name))

    def add_diamond_attestation_user(self, diamond_role, dimaond_ad_group, diamond_permissions, diamond_group_obj_id):
        
        """Add database contained user linked to AD group AZ_ASQL_TDDiamondReader with db role db_diamondreader for Azure SQL diamond attestation """
        print('Start to check and add Diamond attestation role/permissions in Azure sql database {}/{}.'
                                .format(self.sql_server_name,
                                        self.database_name))
        # check and add a database-level db role [db_diamondreader] with specific permissions
        self.add_db_role(diamond_role,
                         diamond_permissions)
        # check and grant db role [db_diamondreader] to the diamond AD group AZ_ASQL_TDDiamondReader
        self.create_contained_database_user(dimaond_ad_group, diamond_group_obj_id)
        self.grant_db_role(dimaond_ad_group, diamond_role)
        print("Done to add database contained user {} with role {} for Diamond attestation in Azure sql database {}/{}."
                                .format(dimaond_ad_group,
                                        diamond_role,
                                        self.sql_server_name,
                                        self.database_name))

    def deploy_schemas(self, schemas):
        if not schemas:
            print('No schemas need to be executed for this deployment.')
            return
        print('Adding schemas {} to {}/{}'.format(schemas, self.sql_server_name ,self.database_name))
        for schema in schemas:
            sql_statement = """IF NOT EXISTS(SELECT * FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME='{0}')
                            BEGIN
                                EXEC sp_executesql N'CREATE SCHEMA {0}';
                            END"""
            self.execute_sql_statement(sql_statement.format(schema))
    
    def execute_sql_statement(self, sqlstatement):
        """execute single sql statement
        """

        print("Begin to execute sql statement " + sqlstatement)

        try:
            cursor = self.dbconn
            cursor.execute(sqlstatement)
            if not self.jdbcConn.autocommit:
                self.jdbcConn.commit()
        except Exception as e:
            self.jdbcConn.rollback()
            self.close_db_conn()
            raise e

        print("Done executing %s on %s/%s ...... " % (sqlstatement, self.sql_server_name, self.database_name))

    def close_db_conn(self):
        """
        check and close database connection
        """
        self.dbconn.close()
        del self.dbconn
        if hasattr(self, 'jdbcConn'):
            self.jdbcConn.close()
            del self.jdbcConn
