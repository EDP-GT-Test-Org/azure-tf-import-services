import pkg_resources
import json
installed_packages = pkg_resources.working_set
installed_packages_list = sorted(["%s==%s" % (i.key, i.version)
   for i in installed_packages])
result_data = {"result":installed_packages_list}
result = json.dumps(result_data,indent=4)
print(result)
#print(json.dumps({'value': installed_packages["name"]}))