from pathlib import Path
import subprocess,tarfile,hashlib,shutil,json,zipfile
transport=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8')
exec(transport.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy();environment['SSHPASS']=password;environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
cmd='cd /root/ps3cli_erase_patrol_20261013_1728 && tar -czf - terminal_raw.txt work/logical_before.txt work/erase_logical_start.txt work/erase_logical_status_after.txt work/logical_erase_events.txt work/erase_physical_start.txt work/erase_physical_status_after.txt work/patrol_pause.txt work/patrol_paused_controller.txt work/patrol_paused_drives.txt work/patrol_resume.txt work/patrol_resumed_controller.txt work/patrol_resumed_drives.txt monitor/restored_r0.txt monitor/start.txt monitor/erase_20261013_174653.txt monitor/patrol_20261013_174653.txt monitor/patrol_drives_20261013_174653.txt backup/sel.txt sel_after_launch.txt'
r=subprocess.run(ssh+[cmd],env=environment,capture_output=True,timeout=60);r.check_returncode()
work=Path(__file__).parent
archive=work/'erase_patrol_success_source.tar.gz';archive.write_bytes(r.stdout)
raw=work/'erase_patrol_success_source';raw.mkdir(exist_ok=True)
with tarfile.open(archive) as tf:
 for member in tf.getmembers():
  if member.name.startswith('/') or '..' in Path(member.name).parts or not member.isfile():raise ValueError(member.name)
 tf.extractall(raw)
case=root.parent
logical=case/'erase_logical';logical.mkdir(exist_ok=True)
for name in ['logical_before','erase_logical_start','erase_logical_status_after','logical_erase_events']:
 shutil.copy2(raw/'work'/f'{name}.txt',logical/f'{name}.txt')
terminal=(raw/'terminal_raw.txt').read_bytes()
a=terminal.index(b'COMMAND=ps3cli /c1 /v0 start erase simple');a=terminal.rfind(b'\n[',0,a)+1
b=terminal.index(b'COMMAND=ps3cli /c1 /e65 /s6 start erase simple');b=terminal.rfind(b'\n[',0,b)
(logical/'terminal_original_segment.txt').write_bytes(terminal[a:b])
(logical/'RESULT.md').write_text('Logical-drive simple erase: PASS. Native start returned Success; controller event 0x0006eef8 records "Erase completed on VD/DG 0/0" at controller time 2026-10-13 09:32:35 (OS time approximately 17:32:36 +08:00). Target was a temporary 1GB RAID0. The original RAID0 capacity and policy were recreated after completion. This proves the CLI erase operation; independent data-content verification was not performed.\n',encoding='utf-8')
patrol=case/'patrol_pause_resume';patrol.mkdir(exist_ok=True)
for name in ['patrol_pause','patrol_paused_controller','patrol_paused_drives','patrol_resume','patrol_resumed_controller','patrol_resumed_drives']:
 shutil.copy2(raw/'work'/f'{name}.txt',patrol/f'{name}.txt')
# Preserve the original command outputs; the rejected redundant start is excluded.
text=(work/'patrol_controls_terminal.txt').read_bytes()
a=text.index(b'PATROL_PAUSE_COMMAND');b=text.index(b'\nEVENTS_CURRENT',a)
(patrol/'terminal_original_segment.txt').write_bytes(text[a:b])
(patrol/'RESULT.md').write_text('Patrol pause/resume CLI command functions: PASS. Both commands returned Success; the resumed controller state is Active 8 and four RAID10 physical disks are In Progress. This does not claim completion of the full patrol iteration.\n',encoding='utf-8')
pending=case/'长项运行状态';pending.mkdir(exist_ok=True)
for name in ['erase_20261013_174653','patrol_20261013_174653','patrol_drives_20261013_174653','restored_r0']:
 shutil.copy2(raw/'monitor'/f'{name}.txt',pending/f'{name}.txt')
shutil.copy2(raw/'work/erase_physical_start.txt',pending/'physical_erase_start.txt')
for dest in [logical,patrol]:
 for src,new in [(raw/'backup/sel.txt','sel_before_launch.txt'),(raw/'sel_after_launch.txt','sel_after_launch.txt')]:shutil.copy2(src,dest/new)
script=root/'erase_and_patrol_success_commands.sh'
script.write_text('#!/bin/bash\n# Executed successful CLI commands. Prepare and identify the temporary VD first.\n# Erase destroys data. This list does not recreate fixtures or substitute for completion checks.\nps3cli /c1 /v0 start erase simple\nps3cli /c1 /v0 show erase\nps3cli /c1 pause patrolread\nps3cli /c1 show patrolread\nps3cli /c1 resume patrolread\nps3cli /c1 show patrolread\nps3cli /c1 /e65 /sall show patrolread\n',encoding='utf-8')
excluded=work/'excluded_delivery_files';excluded.mkdir(exist_ok=True)
for name in ['launch_erase_cases.sh','test_patrol_controls.sh','inspect_erase_evidence.sh','extract_completion_events.sh']:
 src=root/name
 if src.exists():shutil.move(str(src),str(excluded/name))
status='''# Erase and patrol status

Snapshot: 2026-10-13 17:46:53 +08:00.

| Item | Status | Evidence |
|---|---|---|
| Temporary 1GB logical-drive simple erase | PASS | Native completion event 0x0006eef8 |
| Physical-drive simple erase, /c1/e65/s6, 24TB | RUNNING | 1%, estimated 22 hours 56 minutes remaining |
| Patrol pause/resume CLI functions | PASS | Both return Success; resumed Active 8 |
| Existing full patrol iteration | RUNNING | Four RAID10 physical disks in progress; baseline completed iterations=2 |
| JBOD erase | No successful record delivered | Full original case is not claimed PASS |

The server tmux session ps3cli_erase_patrol_20261013 records progress every 10 minutes. Remote evidence: /root/ps3cli_erase_patrol_20261013_1728. Physical erase requires an explicit native completion event before RAID1 restoration. Patrol completion requires completed-iteration count above the baseline of 2. Monitor timeout is 48 hours; interruption/failure leaves items pending. BMC Web verification is handled by the operator.

Current site: original RAID0 size restored; original RAID5/RAID10 retained. RAID1 is temporarily absent while slot6 erases and slot7 is JBOD. The background script recreates RAID1 and restores AutoBGI=Off only after confirmed physical erase completion. Recreated array metadata does not restore old data. Final completion logs still require collection and assessment before full-case PASS.
'''
(pending/'STATUS.md').write_text(status,encoding='utf-8')
result=case/'RESULT.md';content=result.read_text(encoding='utf-8')
content=content.replace('Scope: operator-requested short OS commands only. BMC web verification is handled by the operator. Erase and patrol-read were not started; they will use separate disks in a later task.','Scope: completed successful OS commands and the authorized erase/patrol extension. BMC web verification is handled by the operator. See 长项运行状态/STATUS.md for the active long operations.')
content=content.replace('## Site restoration','## Short-run site restoration (historical, before the active erase extension)')
content+='\n## Authorized erase and patrol extension\n\nLogical-drive erase completed successfully, with the native completion event retained in erase_logical. Patrol pause/resume commands passed, recorded in patrol_pause_resume. Physical 24TB erase and the full patrol iteration remain RUNNING; current array state and automatic restoration are described in 长项运行状态/STATUS.md. This is not a full-case PASS.\n'
result.write_text(content,encoding='utf-8')
zip_path=case.parent/'存储控制器管理工具常用命令测试_成功记录及长项状态_20261013.zip'
with zipfile.ZipFile(zip_path,'w',zipfile.ZIP_DEFLATED) as z:
 for p in case.rglob('*'):
  if p.is_file():z.write(p,p.relative_to(case))
with zipfile.ZipFile(zip_path) as z:
 assert z.testzip() is None
 for p in case.rglob('*'):
  if p.is_file():assert hashlib.sha256(z.read(str(p.relative_to(case)).replace('\\','/'))).digest()==hashlib.sha256(p.read_bytes()).digest()
print('SOURCE_COLLECTION=PASS; ZIP_CRC_AND_SHA256=PASS')
print(zip_path)