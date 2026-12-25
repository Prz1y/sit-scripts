import os
import re
import subprocess
from pathlib import Path

root=Path(__file__).resolve().parent
password=re.search(r"SSHPASS='([^']+)'",Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy()
env['SSHPASS']=password
env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
prefix=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2']
def call(host,command,data=None,timeout=40):
    r=subprocess.run(prefix+['root@'+host,command],input=data,capture_output=True,env=env,timeout=timeout)
    assert password.encode() not in r.stdout+r.stderr
    assert r.returncode==0,(r.returncode,r.stderr.decode(errors='replace'))
    return r.stdout

base='/root/raid10i_supercap_cross_20261021'
expected=call('10.8.149.176','test "$(cat '+base+'/input/process_exit.txt)" = 0 && cat '+base+'/input/input.md5').decode().split()[0]
assert re.fullmatch('[0-9a-f]{32}',expected)
known=subprocess.run(['wsl','--exec','ssh-keygen','-F','10.8.149.176'],capture_output=True,timeout=20)
assert known.returncode==0
call('10.8.149.85','umask 077; cat > '+base+'/known_hosts_A',known.stdout)
call('10.8.149.85','umask 077; cat > '+base+'/askpass_env.sh; chmod 700 '+base+'/askpass_env.sh',b'#!/bin/bash\nprintf "%s\\n" "$SSHPASS"\n')
script='''#!/bin/bash
set -Eeuo pipefail
base=/root/raid10i_supercap_cross_20261021
target=/home/raid10i_supercap_cross_20261021/cardB/in_2
[[ ! -e "$target" ]]
date -Is
export SSHPASS SSH_ASKPASS="$base/askpass_env.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=unused:0
echo 'COMMAND: scp root@10.8.149.176:/home/raid10i_supercap_cross_20261021/cardA/in_1 /home/raid10i_supercap_cross_20261021/cardB/in_2'
scp -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$base/known_hosts_A" root@10.8.149.176:/home/raid10i_supercap_cross_20261021/cardA/in_1 "$target"
echo SCP_EXIT_CODE=0
[[ $(stat -c %s "$target") == 17179869184 ]]
stat -c '%n %s bytes' "$target"
md5sum "$target" | tee "$base/in_2.md5"
date -Is
'''
call('10.8.149.85','cat > '+base+'/scp_input_A_to_B.sh',script.encode())
call('10.8.149.85','bash -n '+base+'/scp_input_A_to_B.sh')
print('SCP_A_TO_B_STARTED',flush=True)
command='read -r SSHPASS; export SSHPASS; bash '+base+'/scp_input_A_to_B.sh > '+base+'/scp_input_A_to_B.txt 2>&1'
r=subprocess.run(prefix+['root@10.8.149.85',command],input=(password+'\n').encode(),capture_output=True,env=env,timeout=600)
assert password.encode() not in r.stdout+r.stderr
output=call('10.8.149.85','cat '+base+'/scp_input_A_to_B.txt')
(root/'scp_input_A_to_B.txt').write_bytes(output)
(root/'scp_input_A_to_B.stderr.txt').write_bytes(r.stderr)
print(output.decode(errors='replace'),flush=True)
print('SSH_EXIT_CODE='+str(r.returncode),flush=True)
assert r.returncode==0 and expected.encode() in output
