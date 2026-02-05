import urllib.request
import json
import sys


def metadata_endpoint_call(metadata_url):
    headers = {'Metadata': 'true'}
    req = urllib.request.Request(url=metadata_url,  headers=headers)
    with urllib.request.urlopen(req) as response:
        raw_json = response.read()
        raw_json = raw_json.decode('utf-8')
    parsed_json = json.loads(raw_json)
    return parsed_json


input = sys.stdin.read()
input_json = json.loads(input)

resource = input_json.get("resource")
client_id = input_json.get("client_id")

jwt_url = "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource={0}&client_id={1}"
jwt_url = jwt_url.format(resource, client_id)

jwt_json = metadata_endpoint_call(jwt_url)
access_token = jwt_json['access_token']

instance_data_json = metadata_endpoint_call('http://169.254.169.254/metadata/instance?api-version=2017-08-01')
vm_name = instance_data_json['compute']['name']
resource_group_name = instance_data_json['compute']['resourceGroupName']
subscription_id = instance_data_json['compute']['subscriptionId']
location = instance_data_json['compute']['location']


result_data = {
  "access_token": access_token,
  "vm_name": vm_name,
  "resource_group_name": resource_group_name,
  "subscription_id": subscription_id,
  "location": location
}

result = json.dumps(result_data, indent=4)
print(result)