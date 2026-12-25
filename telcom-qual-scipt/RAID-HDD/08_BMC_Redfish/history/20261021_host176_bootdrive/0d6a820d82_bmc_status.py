from pathlib import Path
import re,os,subprocess,json,requests
requests.packages.urllib3.disable_warnings()
root=Path(__file__).resolve().parent
s=Path(r'D:/working2/9月/zcode work space/ipmi_poweron_176_launch.sh').read_text()
pw=re.search(r' -P (\S+)',s).group(1).strip("'\"")
session=requests.Session(); session.trust_env=False; session.auth=('yfadmin',pw);session.verify=False
r=session.get('https://10.8.149.6/redfish/v1/Systems',timeout=15);r.raise_for_status()
for member in r.json().get('Members',[]):
    r=session.get('https://10.8.149.6'+member['@odata.id'],timeout=15);r.raise_for_status()
    obj=r.json(); assert obj.get('SerialNumber')=='QMR805KC0006A', 'BMC identity mismatch'
    (root/'bmc_system.json').write_text(json.dumps(obj,ensure_ascii=False,indent=2))
    print(json.dumps({k:obj.get(k) for k in ['SerialNumber','PowerState','Status','Boot','BootProgress','Oem']},ensure_ascii=False,indent=2))
env=os.environ.copy();env['IPMI_PASSWORD']=pw;env['WSLENV']=env.get('WSLENV','')+':IPMI_PASSWORD/u'
for cmd in [['chassis','power','status'],['chassis','bootparam','get','5'],['sel','elist']]:
    r=subprocess.run(['wsl','--exec','ipmitool','-I','lanplus','-H','10.8.149.6','-U','yfadmin','-E']+cmd,capture_output=True,env=env,timeout=30)
    (root/('bmc_'+'_'.join(cmd)+'.txt')).write_bytes(r.stdout)
    print('COMMAND=',cmd,'EXIT=',r.returncode); print(r.stdout.decode(errors='replace')[-5000:])
