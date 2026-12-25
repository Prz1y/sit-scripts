import re,ssl,json,base64,urllib.request
from pathlib import Path
out=Path(r'D:\working2\9月\zcode work space\redfish10i_20261010')
launcher=Path(r'D:\working2\9月\zcode work space\ipmi_poweron_176_launch.sh').read_text(encoding='utf-8-sig')
host=re.search(r'-H\s+(\S+)',launcher).group(1)
user=re.search(r'-U\s+(\S+)',launcher).group(1)
password=re.search(r"-P\s+'([^']+)'",launcher).group(1)
auth=base64.b64encode(f'{user}:{password}'.encode()).decode()
ctx=ssl._create_unverified_context()
for name,uri in [('root','/redfish/v1/'),('system','/redfish/v1/Systems/1')]:
 req=urllib.request.Request('https://'+host+uri,headers={'Authorization':'Basic '+auth},method='GET')
 try:
  with urllib.request.urlopen(req,context=ctx,timeout=12) as r: raw=r.read();status=r.status
  (out/(name+'_probe.json')).write_bytes(raw)
  d=json.loads(raw)
  print(json.dumps({'resource':name,'http':status,'Id':d.get('Id'),'Model':d.get('Model'),'PowerState':d.get('PowerState'),'identity_match':d.get('SerialNumber')=='QMR805KC0006A' if name=='system' else None,'links':{k:v for k,v in d.items() if k in ['Storage','Storages','Oem']}},ensure_ascii=False))
 except Exception as e: print(name,type(e).__name__,str(e))
