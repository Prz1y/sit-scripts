import os,subprocess
from pathlib import Path
root=Path(__file__).parent;script=(root/'item09_os_short.sh').read_bytes().replace(b'\r',b'')
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
syntax=subprocess.run(['wsl','bash','-n'],input=script,capture_output=True,timeout=20);assert syntax.returncode==0,syntax.stderr
remote='/root/item09_os_short_85_20261014.sh'
ssh=['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85']
r=subprocess.run(ssh+['cat > '+remote],input=script,capture_output=True,timeout=30,env=env);assert r.returncode==0
r=subprocess.run(ssh+['bash -n '+remote],capture_output=True,timeout=30,env=env);assert r.returncode==0,r.stderr
r=subprocess.run(ssh+['tmux new-session -d -s item09_os_85_20261014 "bash '+remote+'"'],capture_output=True,timeout=30,env=env)
print('LOCAL_SYNTAX=PASS;UPLOAD=PASS;TARGET_SYNTAX=PASS;TMUX_LAUNCH_EXIT='+str(r.returncode))