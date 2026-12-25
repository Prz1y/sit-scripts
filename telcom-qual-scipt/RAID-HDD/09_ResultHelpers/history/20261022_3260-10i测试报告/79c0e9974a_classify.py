from pathlib import Path
import json,re,collections
O=Path(__file__).parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');d=json.loads((O/'case_files.json').read_text(encoding='utf-8'))
for x in d['files']:
 p=R/x['path']
 if p.suffix.lower()=='.md':
  txt=p.read_text(encoding='utf-8',errors='replace');print('MD',x['path'],'HEAD',txt[:160].replace('\n',' '))
 if p.suffix.lower()=='.json':
  try:j=json.loads(p.read_text(encoding='utf-8-sig'))
  except Exception:continue
  native=isinstance(j,dict) and (any(k.startswith('@odata') for k in j) or any(k in j for k in ['jobs','fio version','Controllers','StorageControllers','Actions','data']))
  if not native:print('DERIVED_JSON',x['path'],'KEYS',list(j)[:9] if isinstance(j,dict) else type(j).__name__)
