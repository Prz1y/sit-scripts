from pathlib import Path
import requests,re,json,sys,datetime
root=Path(__file__).resolve().parent
pw=re.search(r' -P (\S+)',Path(r'D:/working2/9月/zcode work space/ipmi_poweron_176_launch.sh').read_text()).group(1).strip("'\"")
requests.packages.urllib3.disable_warnings()
s=requests.Session();s.trust_env=False;s.auth=('yfadmin',pw);s.verify=False
out=root/(sys.argv[1] if len(sys.argv)>1 else 'bmc_ghs');out.mkdir(exist_ok=True)
def get(path):
    assert path.startswith('/redfish/v1/')
    r=s.get('https://10.8.149.6'+path,timeout=15);r.raise_for_status();obj=r.json()
    (out/(path.strip('/').replace('/','_')+'.json')).write_text(json.dumps(obj,ensure_ascii=False,indent=2),encoding='utf-8')
    return obj
system=get('/redfish/v1/Systems/1');assert system['SerialNumber']=='QMR805KC0006A'
collection=get(system['Storage']['@odata.id'])
queue=[x['@odata.id'] for x in collection.get('Members',[])];seen=set();docs=[]
while queue and len(seen)<45:
    path=queue.pop(0)
    if path in seen or '/Actions/' in path:continue
    seen.add(path);o=get(path);docs.append((path,o))
    for key in ['Members','Drives']:
        queue.extend(x['@odata.id'] for x in o.get(key,[]) if '@odata.id' in x)
    for key in ['Volumes']:
        if isinstance(o.get(key),dict) and '@odata.id' in o[key]:queue.append(o[key]['@odata.id'])
for path,o in docs:
    if o.get('SerialNumber')=='69HV9T8F' or o.get('Id')=='LogicalDrive0':
        print(path,json.dumps(o,ensure_ascii=False,indent=2))
(out/'capture_time.txt').write_text(datetime.datetime.now().astimezone().isoformat(),encoding='utf-8')
print('GET_DOCUMENTS=',len(docs))
