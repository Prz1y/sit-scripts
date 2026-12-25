import os,subprocess
from pathlib import Path
root=Path(r'D:\working2\9月\zcode work space\hii10i_85_20261014')
script=(root/'precheck_ro.sh').read_bytes()
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"]
env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
syntax=subprocess.run(['wsl','bash','-n'],input=script,capture_output=True,timeout=20)
assert syntax.returncode==0,syntax.stderr.decode(errors='replace')
result=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85','bash -s'],input=script,capture_output=True,timeout=90,env=env)
(root/'precheck_stdout.txt').write_bytes(result.stdout)
(root/'precheck_stderr.txt').write_bytes(result.stderr)
print('SSH_EXIT='+str(result.returncode))
print(result.stdout.decode('utf-8',errors='replace'))
print(result.stderr.decode('utf-8',errors='replace'))