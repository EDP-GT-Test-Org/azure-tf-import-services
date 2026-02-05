import pyodbc, struct
from azure.identity import DefaultAzureCredential

terraform_client_ids = {
    'englab': "1da9810c-5a61-4ef2-835b-6aa81f0e9761",
    'qa': "f22798a9-3e13-460f-885f-d266a56466c1",
    'dev': "671bb9bd-79e3-49c6-b462-6190171e3ff7",
    'pat': "1258a951-d651-4339-b51a-8fd30ef58a8c",
    'prod': "d9f39205-9e28-43be-ae25-46c1e40b44d6"
}

env = "englab"
credential = DefaultAzureCredential(managed_identity_client_id=terraform_client_ids[env])
token_bytes = credential.get_token("https://database.windows.net/.default").token.encode("UTF-16-LE")
token_struct = struct.pack(f'<I{len(token_bytes)}s', len(token_bytes), token_bytes)
#print(token_struct)
SQL_COPT_SS_ACCESS_TOKEN = 1256  # This connection option is defined by microsoft in msodbcsql.h
server_fullname = 'e4001-eastus2-asql-1.database.windows.net'
database_name = 'its-madsr-tdai-samples0db'
connection_string = ('Driver={ODBC Driver 18 for SQL Server};Server=tcp:%s,1433;'
                     'Database=%s;Encrypt=yes;TrustServerCertificate=no;Connection Timeout=180;'
                     % (server_fullname, database_name))
print(connection_string)
conn = pyodbc.connect(connection_string, attrs_before={SQL_COPT_SS_ACCESS_TOKEN: token_struct})
print(conn)
print(f"PYODBC connection successful")