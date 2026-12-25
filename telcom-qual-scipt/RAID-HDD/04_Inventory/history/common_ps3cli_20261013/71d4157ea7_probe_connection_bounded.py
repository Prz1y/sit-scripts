from pathlib import Path
import re,socket,subprocess
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
target=re.search(r'Target: ([0-9.]+)/',(project/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
for label,host,port in [('OS_SSH',target,22),('BMC_HTTPS','10.8.149.6',443)]:
 try:
  with socket.create_connection((host,port),timeout=5): print(label+'=REACHABLE')
 except OSError as e: print(label+'=UNREACHABLE '+str(e).replace(host,'[target]'))
try:
 r=subprocess.run(['wsl','--exec','timeout','6','ping','-c','1','-W','2',target],capture_output=True,timeout=10)
 print('WSL_PING_RETURN_CODE='+str(r.returncode))
except subprocess.TimeoutExpired:print('WSL_PING=TIMEOUT')