import hashlib,io,json,os,subprocess,tarfile
from pathlib import Path
work=Path(__file__).parent
remote='/root/ps3cli_item10_os_85_20261014/command/MEMBER/slot0/reboot_refresh'
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
command='cd '+remote+' && sha256sum *.txt reboot_requested_once > sha256_manifest.txt && tar -czf - .'
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85',command],capture_output=True,timeout=45,env=env)
assert r.returncode==0
(work/'member_offline_reboot_refresh_raw.tgz').write_bytes(r.stdout)
target=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\10、模拟掉盘及恢复功能测试\OS下命令模拟掉盘及恢复\20261014_host85_OS\MEMBER\slot0\reboot_refresh')
target.mkdir(parents=True,exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(r.stdout),mode='r:gz') as tar:
 for m in tar.getmembers():
  p=(target/m.name).resolve();assert p.is_relative_to(target.resolve());assert not m.issym() and not m.islnk()
  if m.isdir():p.mkdir(parents=True,exist_ok=True)
  elif m.isfile():p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(tar.extractfile(m).read())
for line in (target/'sha256_manifest.txt').read_text().splitlines():
 digest,name=line.split('  ',1);assert hashlib.sha256((target/name).read_bytes()).hexdigest()==digest,name
assert (target/'boot_id_before.txt').read_text()!=(target/'boot_id_after.txt').read_text()
assert (target/'STATUS.txt').read_text().strip()=='REBOOT_ONCE_VERIFIED_OFFLINE_PRESERVED'
for name in ['member_offline_reboot_precheck_ro.sh','reboot_offline_refresh_once.sh','member_offline_reboot_postcheck_ro.sh']: (target/name).write_bytes((work/name).read_bytes())
report='''# Offline state retention across one operator-requested reboot

Verdict: PASS for verified OS reboot and Offline state retention under Auto Rebuild=Off. BMC refreshed-state observation is pending operator screenshot.

Before boot ID:3278086d-4d96-44bc-9313-52f902d62b8c.
After boot ID:a53e16d5-5594-499c-90a7-ea6616c233d4.
Reboot requested once at2026-10-14T14:12:30+08:00. Returned OS boot time2026-10-14 14:16:58.
Before/after:/c1/e0/s0,serialPPH9YBXP=Offline;RAID1v0=Dgrd;Auto Rebuild=Off;spare0:2=GHS.

Operator reports that BMC on/offline status needs an OS reboot to refresh. This record verifies the reboot and retained OS/native state; the BMC post-reboot display must be observed separately.

Current pause remains in effect. No Online recovery or automatic rebuild resume was executed. Raw before/after states,boot IDs,SEL,scripts and remote/local SHA256 verification retained.
'''
(target/'RESULT.md').write_text(report,encoding='utf-8')
parent=target.parent/'RESULT.md'
s=parent.read_text(encoding='utf-8');s+='\n## Operator-requested reboot refresh\n\nOne OS reboot verified by changed boot ID. NativeOffline/Dgrd/GHS and Auto RebuildOff persisted. See reboot_refresh/RESULT.md. Await BMC post-reboot screenshot before the next mutation.\n';parent.write_text(s,encoding='utf-8')
print('REBOOT_ONCE_VERIFIED;OFFLINE_RETENTION=PASS;RAW_REMOTE_LOCAL_SHA256=PASS;BMC_REFRESH_OBSERVATION_PENDING')