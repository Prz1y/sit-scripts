from pathlib import Path
import shlex,os,subprocess,datetime
source=Path(r'D:\working2\9月\zcode work space\ipmi_poweron_176_launch.sh').read_text(encoding='utf-8')
line=next(x for x in source.splitlines() if x.startswith('exec bash '));args=shlex.split(line)
address=args[args.index('-H')+1];user=args[args.index('-U')+1];secret=args[args.index('-P')+1]
env=os.environ.copy();env['IPMI_PASSWORD']=secret;env['WSLENV']=env.get('WSLENV','')+':IPMI_PASSWORD/u'
base=['wsl','--exec','timeout','35','ipmitool','-I','lanplus','-H',address,'-U',user,'-E','-N','3','-R','1']
out=Path(__file__).parent/'bmc_syncflood_20261014';out.mkdir(exist_ok=True)
for name,cmd in [('sel_elist',['sel','elist']),('sel_time',['sel','time','get']),('power_status',['chassis','power','status'])]:
 r=subprocess.run(base+cmd,env=env,capture_output=True,timeout=45)
 (out/(name+'.txt')).write_bytes(r.stdout)
 print(name+' EXIT='+str(r.returncode))
 print((r.stdout+r.stderr).decode(errors='replace').replace(secret,'[redacted]'))
 if r.returncode:break