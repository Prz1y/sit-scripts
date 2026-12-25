from pathlib import Path
import subprocess
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy();environment['SSHPASS']=password;environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
payload=(root/'monitor_physical_erase_only_20261014.sh').read_bytes().replace(b'\r',b'')
subprocess.run(['wsl','--exec','bash','-n'],input=payload,capture_output=True,check=True)
base='/root/ps3cli_erase_only_20261014_0900'
subprocess.run(ssh+['cat > '+base+'/monitor.sh'],input=payload,env=environment,capture_output=True,check=True,timeout=30)
subprocess.run(ssh+['bash -n '+base+'/monitor.sh'],env=environment,capture_output=True,check=True,timeout=30)
cmd='tmux new-session -d -s ps3cli_erase_only_20261014 "bash '+base+'/monitor.sh"; sleep 3; tmux has-session -t ps3cli_erase_only_20261014; pgrep -af "^bash '+base+'/monitor.sh$"; test ! -f '+base+'/monitor/exit.txt; cat '+base+'/start.txt'
r=subprocess.run(ssh+[cmd],env=environment,capture_output=True,timeout=30);r.check_returncode()
output=r.stdout.decode(errors='replace').replace(target,'[target]').replace(password,'[redacted]')
(Path(__file__).parent/'deploy_erase_only_terminal.txt').write_text(output,encoding='utf-8');print(output)