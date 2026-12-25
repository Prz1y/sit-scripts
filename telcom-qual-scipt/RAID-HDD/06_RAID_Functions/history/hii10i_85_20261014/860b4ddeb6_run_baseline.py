import os,subprocess
from pathlib import Path
root=Path(r'D:\working2\9月\zcode work space\hii10i_85_20261014')
script=(root/'baseline_ro.sh').read_bytes()
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"]
env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
syntax=subprocess.run(['wsl','bash','-n'],input=script,capture_output=True,timeout=20)
assert syntax.returncode==0
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85','bash -s'],input=script,capture_output=True,timeout=90,env=env)
(root/'baseline_stdout.txt').write_bytes(r.stdout)
(root/'baseline_stderr.txt').write_bytes(r.stderr)
print('SSH_EXIT='+str(r.returncode))
text=r.stdout.decode('utf-8',errors='replace')
for line in text.splitlines():
 if any(k in line for k in ['OBSERVED_AT','Status      =','Description =','Serial Number','EID:Slt','|0:','RAID5','RAID10','BOOT_STATE','System Power','SEL_BASELINE']):print(line)