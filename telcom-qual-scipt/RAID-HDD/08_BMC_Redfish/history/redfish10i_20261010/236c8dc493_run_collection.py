import os,re,subprocess,sys,datetime
from pathlib import Path
p=Path(__file__).parent
text=Path(r'D:\working2\9月\zcode work space\ipmi_poweron_176_launch.sh').read_text(encoding='utf-8-sig')
host=re.search(r'-H\s+(\S+)',text).group(1)
env=os.environ.copy()
env['REDFISH_USER']=re.search(r'-U\s+(\S+)',text).group(1)
env['REDFISH_PASSWORD']=re.search(r"-P\s+'([^']+)'",text).group(1)
output=p/('run_'+datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S'))
args=[sys.executable,str(p/'collect_raid_redfish.py'),'--host',host,'--expected-serial','QMR805KC0006A','--output',str(output)]
raise SystemExit(subprocess.run(args,env=env,timeout=300).returncode)
