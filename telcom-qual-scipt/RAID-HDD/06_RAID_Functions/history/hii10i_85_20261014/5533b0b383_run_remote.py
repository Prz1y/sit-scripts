import os,subprocess,sys
from pathlib import Path
root=Path(__file__).parent
name=sys.argv[1];script=(root/name).read_bytes().replace(b'\r',b'')
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"]
env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
syntax=subprocess.run(['wsl','bash','-n'],input=script,capture_output=True,timeout=20)
assert syntax.returncode==0,syntax.stderr
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85','bash -s'],input=script,capture_output=True,timeout=int(sys.argv[2]) if len(sys.argv)>2 else 120,env=env)
(root/(name+'.stdout.txt')).write_bytes(r.stdout)
(root/(name+'.stderr.txt')).write_bytes(r.stderr)
print('SSH_EXIT='+str(r.returncode));print(r.stdout.decode('utf-8',errors='replace'))