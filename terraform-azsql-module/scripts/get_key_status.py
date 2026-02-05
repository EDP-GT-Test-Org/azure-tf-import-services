import sys
import json
import requests
from azure.identity import DefaultAzureCredential

input_vars = json.loads(sys.stdin.read())

terraform_client_ids = {
    'englab': "1da9810c-5a61-4ef2-835b-6aa81f0e9761",
    'qa': "f22798a9-3e13-460f-885f-d266a56466c1",
    'dev': "671bb9bd-79e3-49c6-b462-6190171e3ff7",
    'pat': "1258a951-d651-4339-b51a-8fd30ef58a8c",
    'prod': "d9f39205-9e28-43be-ae25-46c1e40b44d6"
}

key_vault_name = input_vars['key_vault_name']
key_name = input_vars['key_name']
env = input_vars['env']

kv_uri = f"https://{key_vault_name}.vault.azure.net"

credential = DefaultAzureCredential(managed_identity_client_id=terraform_client_ids[env])

token = credential.get_token("https://vault.azure.net/.default").token

key_uri = f"{kv_uri}/keys/{key_name}?api-version=7.1"
headers = {"Authorization" : f"Bearer {token}"}
response = requests.get(key_uri, headers=headers)

if(response.status_code == 200):
    key_data = response.json()
    key_details = {
        "key_id" : key_data["key"]["kid"],
        "key_name": key_name,
        "key_version": key_data["key"]["kid"].split("/")[-1],
        "key_type": key_data["key"]["kty"],
        "exists" : str(True)
    }

    key_id = key_data["key"]["kid"]
    print(f"Key Id : {key_id}", file=sys.stderr)
    print(json.dumps(key_details))
elif response.status_code == 404:
    print(f"Key 404 : ", file=sys.stderr)
    print(json.dumps({"exists": str(False)}))

else:
    print(f"Key 404 {response.json()}: ", file=sys.stderr)
    print(json.dumps({"error": response.json()}))
    sys.exit(1)