import os,re,subprocess,sys
from pathlib import Path

root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\7、存储控制器管理软件测试\存储控制器管理工具常用命令测试\脚本')
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
target=re.search(r'Target: ([0-9.]+)/', (project/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
config=Path(r'D:\randomaistuff\.codex\AGENTS.md').read_text(encoding='utf-8')
password=re.search(r"SSHPASS='([^']+)'",config).group(1)
source=root/sys.argv[1]
payload=source.read_bytes().replace(b'\r',b'')
environment=os.environ.copy()
environment['SSHPASS']=password
environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2','root@'+target]
local=subprocess.run(['wsl','--exec','bash','-n'],input=payload,capture_output=True,timeout=25)
if local.returncode: sys.exit('Local syntax check failed')
check=subprocess.run(ssh+['bash -n'],input=payload,capture_output=True,env=environment,timeout=35)
if check.returncode:
    print(check.stderr.decode(errors='replace').replace(target,'[target]').replace(password,'[redacted]'))
    sys.exit('Remote syntax check failed')
run=subprocess.run(ssh+['bash -s'],input=payload,capture_output=True,env=environment,timeout=300)
output=run.stdout.decode(errors='replace').replace(target,'[target]').replace(password,'[redacted]')
output=re.sub(r'\b10\.8\.149\.\d{1,3}\b','[address redacted]',output)
destination=Path(r'D:\working2\9月\zcode work space\common_ps3cli_20261013')/sys.argv[2]
destination.write_text(output,encoding='utf-8')
print(output if len(output)<20000 else 'Output archived: '+destination.name)
print('SSH_EXIT_CODE='+str(run.returncode))
if run.returncode: print(run.stderr.decode(errors='replace').replace(target,'[target]').replace(password,'[redacted]'))
