import os,subprocess,sys
from pathlib import Path
root=Path(__file__).parent;name=sys.argv[1];script=(root/name).read_bytes().replace(b'\r',b'')
remote='/root/'+name
assert name.endswith('.sh') and '/' not in name and '\\' not in name
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
ssh=['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85']
r=subprocess.run(['wsl','bash','-n'],input=script,capture_output=True,timeout=20);assert r.returncode==0,r.stderr
r=subprocess.run(ssh+['cat > '+remote],input=script,capture_output=True,timeout=30,env=env);assert r.returncode==0,r.stderr
r=subprocess.run(ssh+['bash -n '+remote],capture_output=True,timeout=30,env=env);assert r.returncode==0,r.stderr
command=('tmux new-session -d -s '+sys.argv[2]+' "bash '+remote+'"') if len(sys.argv)>2 else 'bash '+remote
r=subprocess.run(ssh+[command],capture_output=True,timeout=90,env=env)
(root/(name+'.deploy_stdout.txt')).write_bytes(r.stdout);(root/(name+'.deploy_stderr.txt')).write_bytes(r.stderr)
print('SYNTAX_LOCAL_AND_TARGET=PASS;EXECUTION_OR_LAUNCH_EXIT='+str(r.returncode));print(r.stdout.decode('utf-8',errors='replace')[-3500:])