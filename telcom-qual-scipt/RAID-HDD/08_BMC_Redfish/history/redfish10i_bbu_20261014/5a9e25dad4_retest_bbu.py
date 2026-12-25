"""Retest BBU fields using four read-only Redfish GETs."""
import base64, datetime, hashlib, json, re, ssl, urllib.request
from pathlib import Path
root=Path(r'D:\working2\9月\zcode work space')
config=(root/'ipmi_poweron_176_launch.sh').read_text(encoding='utf-8-sig')
host=re.search(r'-H\s+(\S+)',config).group(1)
user=re.search(r'-U\s+(\S+)',config).group(1)
password=re.search(r"-P\s+'([^']+)'",config).group(1)
stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
out=root/'redfish10i_bbu_20261014'/stamp
out.mkdir(parents=True,exist_ok=False)
context=ssl._create_unverified_context()
auth=base64.b64encode((user+':'+password).encode()).decode()
index=[]
def get(uri):
    filename=f'{len(index):03d}_'+uri.rsplit('/',1)[-1]+'.json'
    row={'uri':uri,'method':'GET','observed_at':datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),'file':filename}
    try:
        request=urllib.request.Request('https://'+host+uri,headers={'Authorization':'Basic '+auth,'Accept':'application/json'},method='GET')
        with urllib.request.urlopen(request,context=context,timeout=15) as response:
            raw=response.read(); row['http']=response.status
        (out/filename).write_bytes(raw)
        row['sha256']=hashlib.sha256(raw).hexdigest()
        data=json.loads(raw)
    except Exception as exc:
        row['error']=type(exc).__name__; data=None
    index.append(row)
    (out/'index.json').write_text(json.dumps(index,indent=2),encoding='utf-8')
    return data
system=get('/redfish/v1/Systems/1')
if not system or system.get('SerialNumber')!='QMR805KC0006A':
    print(json.dumps({'status':'PENDING_CAPTURE','reason':'Target identity unavailable or mismatched','evidence':str(out)})); raise SystemExit(2)
inventory=get('/redfish/v1/Systems/1/Oem/Chinatelecom/Inventory/RAID')
rows=[]
for card in ['RAIDStorage0','RAIDStorage1']:
    data=get('/redfish/v1/Systems/1/Storages/'+card)
    if not data:
        rows.append({'card':card,'status':'PENDING_CAPTURE'}); continue
    for controller in data.get('StorageControllers',[]):
        public=controller.get('Oem',{}).get('Public',{})
        model=public.get('CapacitanceName')
        state=public.get('CapacitanceStatus',{}).get('State')
        health=public.get('CapacitanceStatus',{}).get('Health')
        target='10i' in str(controller.get('CardModel',public.get('CardModel',''))).lower()
        rows.append({'card':card,'controller':controller.get('Name'),'serial':controller.get('SerialNumber'),'CardModel':controller.get('CardModel'),'FirmwareVersion':controller.get('FirmwareVersion'),'CapacitanceName':model,'CapacitanceStatus':public.get('CapacitanceStatus'),'BBUModel':'PASS' if target and isinstance(model,str) and model.strip() and state!='Absent' else 'PENDING_HARDWARE_ABSENT' if state=='Absent' else 'FAIL_MISSING','BBUHealth':'PASS' if target and isinstance(health,str) and health and state!='Absent' else 'PENDING_HARDWARE_ABSENT' if state=='Absent' else 'FAIL_MISSING','target_match':target})
result={'observed_at':datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),'identity_match':True,'power_state':system.get('PowerState'),'criterion':'For each 10i controller, BBUModel maps to Oem.Public.CapacitanceName (nonempty string); BBUHealth maps to Oem.Public.CapacitanceStatus.Health (nonempty string). State=Absent remains pending. GET verifies reported fields only.','results':rows,'requests':len(index)}
(out/'results.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(result,ensure_ascii=False)); print('Evidence: '+str(out))