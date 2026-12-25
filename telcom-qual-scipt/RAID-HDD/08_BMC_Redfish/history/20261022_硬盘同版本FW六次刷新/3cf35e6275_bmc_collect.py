import urllib.request,ssl,base64,re,json,sys
from pathlib import Path
out=Path(__file__).parent/sys.argv[1];out.mkdir(exist_ok=True)
s=Path('D:/working2/9月/zcode work space/ipmi_poweron_176_launch.sh').read_text(encoding='utf-8')
p=re.search(r' -P (\S+)',s).group(1).strip("\"'")
a=base64.b64encode(('yfadmin:'+p).encode()).decode()
def get(uri):
 req=urllib.request.Request('https://10.8.149.6'+uri,headers={'Authorization':'Basic '+a})
 with urllib.request.urlopen(req,context=ssl._create_unverified_context(),timeout=15) as r: data=json.load(r)
 (out/(re.sub('[^a-zA-Z0-9]','_',uri)+'.json')).write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
 return data
assert get('/redfish/v1/Systems/1')['SerialNumber']=='QMR805KC0006A'
root=get('/redfish/v1/Managers')
for m in root['Members']:
 manager=get(m['@odata.id'])
 uri=manager.get('LogServices',{}).get('@odata.id')
 if uri:
  for service in get(uri)['Members']:
   obj=get(service['@odata.id']); entries=obj.get('Entries',{}).get('@odata.id')
   if entries:
    data=get(entries)
    while data.get('Members@odata.nextLink') or data.get('@odata.nextLink'):
     data=get(data.get('Members@odata.nextLink') or data.get('@odata.nextLink'))
print('BMC_IDENTITY_AND_LOGS_CAPTURED='+str(len(list(out.glob('*.json')))))
for scope in ['/redfish/v1/Systems/1','/redfish/v1/Chassis/1']:
 obj=get(scope);uri=obj.get('LogServices',{}).get('@odata.id')
 if uri:
  for service in get(uri)['Members']:
   obj=get(service['@odata.id']);entries=obj.get('Entries',{}).get('@odata.id')
   if entries:
    data=get(entries)
    while data.get('Members@odata.nextLink') or data.get('@odata.nextLink'):
     data=get(data.get('Members@odata.nextLink') or data.get('@odata.nextLink'))
print('ALL_LOGS_CAPTURED='+str(len(list(out.glob('*.json')))))
