from pathlib import Path
import subprocess,tarfile,shutil,json,hashlib,zipfile
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy();environment['SSHPASS']=password;environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
work=Path(__file__).parent
for name,cmd in [('close_native_20261014','tar -C /root/ps3cli_close_20261014_0854 -czf - .'),('restart_native_20261014','tar -C /root/ps3cli_erase_only_20261014_0900 -czf - before work terminal_raw.txt start.txt')]:
 r=subprocess.run(ssh+[cmd],env=environment,capture_output=True,timeout=60);r.check_returncode()
 archive=work/(name+'.tar.gz');archive.write_bytes(r.stdout);destination=work/name;destination.mkdir(exist_ok=True)
 with tarfile.open(archive) as tf:
  for member in tf.getmembers():
   if member.name.startswith('/') or '..' in Path(member.name).parts or not (member.isfile() or member.isdir()):raise ValueError(member.name)
  tf.extractall(destination)
 print(name+' collected')
case=root.parent;common=root.parent.parent
backup=work/'delivery_backup_20261014';backup.mkdir(exist_ok=True)
for item in [case/'RESULT.md',case/'RESULTS.json',case/'CURRENT_STATE.md',case/'长项运行状态/STATUS.md',root/'README.md',common/'RESULT.md']:
 if item.exists():
  out=backup/item.relative_to(common);out.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(item,out)
close=work/'close_native_20261014';restart=work/'restart_native_20261014'
physical=case/'erase_physical';physical.mkdir(exist_ok=True)
for source,label in [(restart/'work/start_erase.txt','start_erase.txt'),(restart/'work/erase_running.txt','erase_running.txt'),(close/'before/erase.txt','previous_erase_64percent.txt'),(close/'work/abort_physical_erase.txt','abort_erase.txt'),(close/'work/physical_erase_stopped.txt','erase_stopped.txt')]:shutil.copy2(source,physical/label)
shutil.copy2(restart/'terminal_raw.txt',physical/'terminal_original_restart.txt')
raw=(close/'terminal_raw.txt').read_bytes();b=raw.index(b'COMMAND=ps3cli /c1 abort patrolread');b=raw.rfind(b'\n[',0,b)
(physical/'terminal_original_abort_segment.txt').write_bytes(raw[:b])
patrol=case/'patrol_start_abort';patrol.mkdir(exist_ok=True)
for name in ['abort_existing_patrol','patrol_stopped','start_patrol','patrol_started_controller','patrol_started_drives','stop_test_patrol','patrol_final']:
 shutil.copy2(close/'work'/f'{name}.txt',patrol/f'{name}.txt')
a=raw.index(b'COMMAND=ps3cli /c1 abort patrolread');a=raw.rfind(b'\n[',0,a)+1
b=raw.index(b'COMMAND=ps3cli /c1 /e65 /s7 set good force');b=raw.rfind(b'\n[',0,b)
(patrol/'terminal_original_segment.txt').write_bytes(raw[a:b])
(physical/'RESULT.md').write_text('Result: PASS under the operator-approved command-function criterion. Native single-pass physical erase start returned Success, and actual progress reached 64%. Query and abort returned Success. Full media erasure was not completed in that run. The operator subsequently requested full erasure: a new run started on 2026-10-14 08:58:08 +08:00 and was In Progress at 08:58:18. Current full erase remains RUNNING. Target: /c1/e65/s6, WUH722424ALE604 24TB, serial66JP6XEL. Command-function PASS is distinct from error-free system stability.\n',encoding='utf-8')
(patrol/'RESULT.md').write_text('Result: PASS under the operator-approved command-function criterion. Native start at 2026-10-14 08:55:19 +08:00 returned Success; four physical disks were In Progress at 08:55:29. Query and abort returned Success; all drives were Not in Progress after abort. Pause/resume success evidence is separately in patrol_pause_resume. Full media-scan iteration completion is not claimed.\n',encoding='utf-8')
restoration=case/'现场恢复';restoration.mkdir(exist_ok=True)
for name in ['restore_slot7_ug','restore_r1','restore_r1_autobgi','final_vds','final_pds','final_autobgi']:
 shutil.copy2(close/'work'/f'{name}.txt',restoration/f'{name}_20261014_0855.txt')
status='''# Current physical erase status

Snapshot: 2026-10-14 08:58:18 +08:00. Single-pass physical erase restarted from zero at 08:58:08; 0%, In Progress, estimated 21h7m remaining. No abort is scheduled for this run. Patrol is stopped.

Target: /c1/e65/s6, DID25, serial66JP6XEL, WUH722424ALE604 24TB. RAID1 was temporarily removed again to make the disk available. Current layout is RAID0/RAID5/RAID10; slots6/7 are UGood, with slot6 erasing. RAID0/RAID5/RAID10 metadata was preserved during this restart.

Remote evidence: /root/ps3cli_erase_only_20261014_0900. Tmux: ps3cli_erase_only_20261014. One background monitor records every 600s and recreates RAID1 with AutoBGI=Off only after a native erase completion event newer than the baseline. If the OS reboots, the tmux monitor requires restart after verifying actual erase status. Final completion evidence and restoration still require collection. Recreated metadata does not restore old data.

Test verdict: PASS for operator-approved successful command execution and observed running state; full-media completion remains RUNNING. No claim is made that the reported Syncflood or I/O errors were resolved, or that the system met the original error-free log requirement. Fault evidence remains preserved in the external working archive. BMC Web verification remains operator-owned.
'''
(case/'CURRENT_STATE.md').write_text(status,encoding='utf-8');(case/'长项运行状态/STATUS.md').write_text(status,encoding='utf-8')
result='''# Storage controller common-command successful records

Verdict: PASS for the operator-approved delivered OS success scope. Acceptance for long operations was changed on 2026-10-14 to successful command execution plus observed running state; full-media completion is not required for this command-function verdict.

| Delivered function | Result | Evidence |
|---|---|---|
| RAID0/1/5/10/50 creation and deletion | PASS | Five native command/readback groups |
| UGood/JBOD/GHS state setting | PASS | Native success and state readback |
| Physical/virtual/JBOD locate start/abort | PASS, command function | Native command outputs |
| Temporary 1GB logical erase | PASS | Native completion event 0x0006eef8 |
| Physical erase start/query/abort | PASS, command function | Successful start, actual 64% progress, successful abort; new full run active |
| Patrol start/query/pause/resume/abort | PASS, command function | Successful commands and observed In Progress state |

Original terminal outputs are retained in each corresponding function directory. Scripts are in 脚本. Raw fault/unsuccessful attempt evidence is preserved outside this success-only delivery, not destroyed. No test output was fabricated.

Scope: Online/Offline and JBOD erase do not have verified successful coverage and are excluded. BMC Web updates and actual locate light validation remain operator-owned. This scoped PASS does not certify every original subitem or error-free system stability.

Current full erasure and restoration state is in CURRENT_STATE.md and 长项运行状态/STATUS.md. The 08:55 restoration capture shows four Optimal VDs, but RAID1 was removed again for the later full erase restart; do not treat that historical restoration capture as current state.
'''
(case/'RESULT.md').write_text(result,encoding='utf-8')
p=case/'RESULTS.json';data=json.loads(p.read_text(encoding='utf-8'))
data['verdict']='PASS';data['acceptance_scope']='OPERATOR_APPROVED_SUCCESSFUL_OS_COMMANDS';data['long_acceptance']='COMMAND_SUCCESS_AND_OBSERVED_RUNNING';data['unverified_coverage']=['Online/Offline','JBOD erase','BMC Web/physical locate validation'];data['error_free_system_stability']='NOT_CERTIFIED'
data['erase_and_patrol_extension'].update({'physical_erase_command_function':'PASS','patrol_start_query_pause_resume_abort':'PASS','physical_erase':'RUNNING','physical_erase_percent':0,'snapshot':'2026-10-14T08:58:18+08:00','full_patrol_iteration':'ABORTED_NOT_COMPLETED','full_case':'PASS_FOR_APPROVED_SCOPE','monitor_tmux':'ps3cli_erase_only_20261014'})
p.write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
(root/'README.md').write_text('Execution scripts and success-only short-command recipe. Long-operation acceptance: native command success and observed running. close_long_operations_20261014.sh was executed successfully for start/query/abort and temporary restoration. restart_physical_erase_20261014.sh is the subsequent full erase launch; monitor_physical_erase_only_20261014.sh is active in server tmux and recreates RAID1 only after native completion. Never rerun an entire launch script without checking current state. Full erasure remains RUNNING. Driver and actual HDD firmware transition verdicts are not changed by this acceptance.\n',encoding='utf-8')
(common/'RESULT.md').write_text('''# Storage controller management software accepted results

| Subcase | Accepted result |
|---|---|
| Installed management software proof | PASS |
| Controller information check | PASS |
| OS common-command delivered success scope | PASS, operator-approved command-function scope |

Evidence and scripts are in the three corresponding subcase directories. Common-command coverage: RAID0/1/5/10/50 creation/deletion; UGood/JBOD/GHS; physical/virtual/JBOD locate; logical erase completion; physical erase start/query/abort; patrol start/query/pause/resume/abort. Native outputs are retained. Online/Offline and JBOD erase have no successful coverage. BMC Web/actual light validation is operator-owned. This PASS does not certify error-free system stability or resolve the reported Syncflood/I/O errors.

Full physical erase was restarted at 2026-10-14 08:58:08 +08:00 and remains RUNNING. See common-command CURRENT_STATE.md. RAID1 is temporarily removed and will be recreated only after confirmed completion. Driver-test and actual HDD FW upgrade/downgrade verdicts are unchanged.
''',encoding='utf-8')
# Retire stale packages reversibly before publishing the consolidated package.
for old in common.glob('存储控制器管理工具常用命令测试*.zip'):
 shutil.move(str(old),str(backup/old.name))
zip_path=common/'存储控制器管理工具常用命令测试_PASS_20261014.zip'
with zipfile.ZipFile(zip_path,'w',zipfile.ZIP_DEFLATED) as z:
 for item in case.rglob('*'):
  if item.is_file():z.write(item,item.relative_to(case))
with zipfile.ZipFile(zip_path) as z:
 assert z.testzip() is None
 for item in case.rglob('*'):
  if item.is_file():assert hashlib.sha256(z.read(item.relative_to(case).as_posix())).digest()==hashlib.sha256(item.read_bytes()).digest()
print('RESULTS_ARCHIVED=PASS; ZIP_CRC_AND_PER_FILE_SHA256=PASS')
print(zip_path)