import importlib.util,json,re,ssl,sys,urllib.request,datetime
from pathlib import Path
sys.argv=['remote_execute.py','bmc']
spec=importlib.util.spec_from_file_location('transport',Path(__file__).with_name('remote_execute.py'))
t=importlib.util.module_from_spec(spec);spec.loader.exec_module(t)
out=Path(__file__).parent.parent/'预检查'/'BMC日志采集'
out.mkdir(exist_ok=True)
raw=t.call("ipmitool lan print 1")
match=re.search(rb'IP Address\s*:\s*([0-9.]+)',raw)
if not match:raise RuntimeError('BMC address unavailable')
address=match.group(1).decode()
record={'captured_at':datetime.datetime.now().astimezone().isoformat(),'certificate_validation':True,'bmc_log_verdict':'PENDING'}
try:
 with urllib.request.urlopen('https://'+address+'/redfish/v1/',context=ssl.create_default_context(),timeout=20) as r:
  (out/'redfish_root.json').write_bytes(r.read());record['root_http_status']=r.status
 record['missing']='Authenticated BMC LogServices entries are not yet collected.'
except Exception as e:
 record['error']=str(e).replace(address,'[BMC address]')
 record['missing']='BMC LogServices entries could not be collected through validated HTTPS.'
(out/'capture_status.json').write_text(json.dumps(record,indent=2),encoding='utf-8')
print(json.dumps(record))