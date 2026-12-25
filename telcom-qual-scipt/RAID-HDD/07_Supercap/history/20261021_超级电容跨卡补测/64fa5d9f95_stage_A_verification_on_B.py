import os
import re
import subprocess
from pathlib import Path

root=Path(__file__).resolve().parent
password=re.search(r"SSHPASS='([^']+)'",Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy()
env['SSHPASS']=password
env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2']
base='/root/raid10i_supercap_cross_20261021'
command='test "$(cat '+base+'/recovery/process_exit.txt)" = 0 && cat '+base+'/recovery/md5.txt'
r=subprocess.run(ssh+['root@10.8.149.176',command],capture_output=True,env=env,timeout=40)
assert password.encode() not in r.stdout+r.stderr
assert r.returncode==0
lines=r.stdout.decode().splitlines()
assert len(lines)==2 and all(l.startswith('8b4ca4e856e34d537cc31b600392bc3e ') for l in lines)
(root/'card_A_verified.txt').write_bytes(r.stdout)
r=subprocess.run(ssh+['root@10.8.149.85','umask 077; cat > '+base+'/card_A_verified.md5'],input=b'8b4ca4e856e34d537cc31b600392bc3e\n',capture_output=True,env=env,timeout=40)
assert r.returncode==0
print('CARD_A_MD5_MATCH_CONFIRMED; cleanup verification marker staged on B')
