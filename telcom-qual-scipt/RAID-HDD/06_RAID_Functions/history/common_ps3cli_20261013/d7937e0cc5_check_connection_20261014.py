from pathlib import Path
import subprocess
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
r=subprocess.run(['ping','-n','2','-w','1500',target],capture_output=True,timeout=8)
print('WINDOWS_PING_RETURN_CODE='+str(r.returncode))
r=subprocess.run(['wsl','--exec','bash','-c','ip route get "$1"; ping -c 2 -W 2 "$1"','check',target],capture_output=True,timeout=12)
out=r.stdout.decode(errors='replace');out=re.sub(r'\b(?:\d{1,3}\.){3}\d{1,3}\b','[address]',out)
print(out);print('WSL_NETWORK_RETURN_CODE='+str(r.returncode))