from pathlib import Path
import re,json,hashlib
root=Path('5、存硬盘FW升降级测试')
raw=(root/'预检查'/'disk_precheck_20261013.txt').read_text(encoding='utf-8')
models=re.findall(r'Model Number\s*=\s*(\S+)',raw)
versions=re.findall(r'Firmware Revision\s*=\s*(\S+)',raw)
result={'status':'NOT_STARTED','reason':'A second firmware version compatible with the current disk model has not been established.','machine_process_gate':'ACTIVE_TEST_CANDIDATES=0' in raw,'disk_count':len(models),'models':sorted(set(models)),'disk_firmware':sorted(set(versions)),'images':[]}
for p in (root/'FW').glob('*.fst'):
 b=p.read_bytes();identifiers=[x.decode('ascii') for x in re.findall(rb'[ -~]{8,}',b) if re.fullmatch(rb'(?:LVGA|PPGA)[A-Z0-9]{4}',x)]
 result['images'].append({'filename':p.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'version_strings':sorted(set(identifiers))})
(root/'预检查'/'firmware_inventory.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(json.dumps(result,indent=2))