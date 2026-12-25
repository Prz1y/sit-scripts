from pathlib import Path
import subprocess
transport=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8')
exec(transport.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy()
environment['SSHPASS']=password
environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
payload=(root/'monitor_erase_patrol.sh').read_bytes().replace(b'\r',b'')
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
subprocess.run(['wsl','--exec','bash','-n'],input=payload,check=True,capture_output=True)
subprocess.run(ssh+['cat > /root/ps3cli_erase_patrol_20261013_1728/monitor_erase_patrol.sh'],input=payload,env=environment,check=True,capture_output=True,timeout=30)
subprocess.run(ssh+['bash -n /root/ps3cli_erase_patrol_20261013_1728/monitor_erase_patrol.sh'],env=environment,check=True,capture_output=True,timeout=30)
print('UPLOAD_AND_SYNTAX_CHECK=PASS')