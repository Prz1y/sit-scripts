import os,re,subprocess,sys,time
from pathlib import Path
from datetime import datetime
root=Path(__file__).resolve().parent
pw=re.search(r"SSHPASS='([^']+)'",Path(r'D:/randomaistuff/_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy();env['SSHPASS']=pw;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
command=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=5','-o','ConnectionAttempts=1','-o','StrictHostKeyChecking=yes','root@10.8.149.176','cat /proc/sys/kernel/random/boot_id']
with (root/'boot_poll.txt').open('a',encoding='utf-8') as log:
    for i in range(16):
        try:
            r=subprocess.run(command,capture_output=True,env=env,timeout=12)
            ready=r.returncode==0 and r.stdout.strip()!=b'1fcf2bca-4423-4b86-a94a-a4f77161c46d'
        except subprocess.TimeoutExpired:ready=False
        line=datetime.now().astimezone().isoformat(timespec='seconds')+' '+('NEW_BOOT_SSH_READY' if ready else 'SSH_NOT_READY')
        print(line,flush=True);log.write(line+'\n');log.flush()
        if ready:
            raise SystemExit(subprocess.run([sys.executable,str(root/'remote.py'),'postcheck.sh','postcheck.txt'],timeout=120).returncode)
        time.sleep(30)
raise SystemExit('BOOT_WAIT_LIMIT_REACHED')
