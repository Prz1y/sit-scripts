from pathlib import Path
import re,json,hashlib,shutil,zipfile
root=Path(__file__).parent.parent
def read(p):return p.read_text(encoding='utf-8',errors='replace')
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
rows=[]
allowed=[r'expect fw state:PS3_FW_STATE_FAULT, doorbell_trigger is 2',r'register write reset,val:0x1',r'ps3 fw state reset to ready successfully']
review=json.loads(read(root/'预检查'/'review_candidates.json'))
for direction,folder,target in [('downgrade','FW降级测试','2.6.0.23'),('upgrade','FW升级测试','2.7.0.22')]:
 base=root/folder
 for n in range(1,4):
  label=direction+f'{n:02d}';d=base/label
  checks={
   'flash_exit_zero':read(d/'flash_exit.txt').strip()=='0',
   'flash_status_success':bool(re.search(r'Status\s*=\s*Success',read(d/'flash.txt'))),
   'restart_exit_zero':read(d/'restart_exit.txt').strip()=='0',
   'restart_status_success':bool(re.search(r'Status\s*=\s*Success',read(d/'restart.txt'))),
   'target_version':re.search(r'Firmware Version\s*=\s*(\S+)',read(d/'controller_after.txt')).group(1)==target,
   'controller_optimal':bool(re.search(r'Controller Status\s*=\s*Optimal',read(d/'controller_after.txt'))),
   'block_enumeration_configuration_and_boot_unchanged':all((d/(x+'_diff.txt')).stat().st_size==0 for x in ('boot','lsblk','scsi_mapping','config')),
   'round_exit_zero':bool(re.search(r'EXIT_CODE=0\s*$',read(d/'execution.txt'))),
   'image_sha256_ok':': OK' in read(d/'image_hash.txt'),
   'sel_unchanged':read(d/'sel_before.txt')==read(d/'sel_after.txt'),
  }
  candidate=next(x for x in review if x['round']==label)
  unknown=[line for log,lines in candidate['review_candidates'].items() for line in lines if not any(re.search(p,line) for p in allowed)]
  kernel=read(d/'dmesg_new.txt')
  checks['os_log_no_unexpected_error']=not unknown and all(s in kernel for s in ('cli cx restart return success','IOC outstanding: 0','ps3 fw state reset to ready successfully','hard recovery success!'))
  checks['no_inflight_scsi_command_at_reset']=all(x=='0' for x in re.findall(r'force stop scsi cmd count\[(\d+)\]',kernel))
  if not all(checks.values()):raise RuntimeError('Unexpected failed review criteria: '+label+' '+str(checks))
  result={'round':label,'target_version':target,'flash_and_state':'PASS','os_logs':'PASS','sel':'PASS','bmc_independent_logs':'PENDING','case_verdict':'PENDING','checks':checks,'log_note':'The symbolic FAULT/reset messages are correlated with the requested controller restart and the subsequent successful recovery. SCSI scan notices are retained; actual VD/PD/block mappings remain unchanged. No unexpected error/fail/warning candidate remains.','unknown_error_candidates':unknown}
  (d/'reviewed_result.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
  rows.append({'round':label,'start':read(d/'start.txt').strip(),'end':read(d/'end.txt').strip(),'target':target,'function':'PASS','os':'PASS','sel':'PASS','bmc':'PENDING','case':'PENDING'})
 scripts=base/'脚本';scripts.mkdir(exist_ok=True)
 for src in (root/'脚本').iterdir():
  if src.is_file():shutil.copy2(src,scripts/src.name)
 shutil.copytree(root/'预检查'/'BMC日志采集',base/'BMC日志采集')
 subset=[r for r in rows if r['round'].startswith(direction)]
 report=['# Firmware '+direction+' test result','','Case verdict: PENDING. Firmware transitions and state verification: PASS (3/3).','','| Round | Start (+08:00) | End (+08:00) | Actual target FW | Flash/state | OS logs | SEL | BMC independent logs | Case |','|---|---|---|---|---|---|---|---|---|']
 for r in subset:report.append('| '+' | '.join(r[k] for k in ('round','start','end','target','function','os','sel','bmc','case'))+' |')
 report.extend(['','Acceptance: successful firmware change, normal system/controller/disk state, no new test-related errors in dmesg/messages/BMC logs/SEL.','','All download and restart return codes are zero. Target versions and Optimal states were read back. VD/PD configuration, error counters, SCSI mapping, block state and boot ID did not change. SEL text did not change.','', 'OS log assessment: requested controller restart produces symbolic PS3_FW_STATE_FAULT/reset messages, followed by reset-to-ready, initialization and hard-recovery success. No in-flight SCSI command was stopped. Device-scan notices were retained, with unchanged actual disk enumeration. These are recorded restart observations; no unexpected error/fail/warning candidate remained.','','Missing evidence: BMC independent LogServices entries. Validated HTTPS failed with CERTIFICATE_VERIFY_FAILED. BMC SEL and mc-info snapshots are available, but are not substituted for independent BMC logs.','','Evidence: round directories contain raw execution/download/restart output, snapshots, full logs, differences and reviewed_result.json. The original result.txt is the runner checkpoint; reviewed_result.json is the final local review. Scripts used are in 脚本.','','No whole-system reboot occurred. Final shared test firmware is 2.7.0.22.'])
 (base/'RESULT.md').write_text('\n'.join(report)+'\n',encoding='utf-8')
ordered=sorted(rows,key=lambda r:r['start'])
summary=['# Storage controller firmware upgrade/downgrade test','','Observation date: 2026-10-13, Asia/Shanghai.','Firmware transitions: COMPLETE, 6/6 PASS. Full case verdict: PENDING (independent BMC logs missing).','','Target: system QMR805KC0006A, ps3cli /c1, Linkdata 3260-10i 4G, serial P02010060AS14347.','','| Transition | Start (+08:00) | End (+08:00) | Target FW | Flash/state | OS logs | SEL | BMC independent logs | Case |','|---|---|---|---|---|---|---|---|---|']
for r in ordered:summary.append('| '+' | '.join(r[k] for k in ('round','start','end','target','function','os','sel','bmc','case'))+' |')
summary.extend(['','Final readback: both /c0 and /c1 report firmware 2.7.0.22 and Controller Status Optimal. /c1 retains 4 Optimal VDs and 12 Online physical drives. Boot ID is unchanged throughout.','','Method: ps3cli /c1 download file=<10i firmware image> noverchk, followed by ps3cli /c1 restart. Remote uploaded hashes match local images.','','OS logs contain the controlled restart sequence and SCSI scan notices; all six sequences end in successful recovery with stable actual configuration and enumeration. No unexpected error/fail/warning candidate was found. SEL has no new entries.','','Independent BMC logs remain missing because certificate-validated HTTPS failed. The access error is in 预检查/BMC日志采集/capture_status.json. This prevents a full case PASS.','','Results: FW升级测试 and FW降级测试; each contains three round directories, RESULT.md, 脚本 and BMC日志采集 status. Source firmware images are preserved in fw. Initial pre-flash query failure is preserved under 预检查 and is not counted as a firmware transition.','','No array creation/deletion, initialization, disk write, log clearing or whole-system reboot was performed.'])
(root/'SUMMARY.md').write_text('\n'.join(summary)+'\n',encoding='utf-8')
(root/'RESULTS.json').write_text(json.dumps({'transitions_complete':6,'functional_verdict':'PASS','case_verdict':'PENDING','final_firmware':'2.7.0.22','rounds':ordered},indent=2),encoding='utf-8')
plan=root/'EXECUTION_PLAN.md';plan.write_text(read(plan).replace('Status: Running.','Status: Six transitions completed. Full-case acceptance is Pending because independent BMC logs are missing.'),encoding='utf-8')
for folder in ('FW升级测试','FW降级测试'):
 base=root/folder
 # Copy this packaging script after it has generated the reviewed results.
 shutil.copy2(Path(__file__),base/'脚本'/Path(__file__).name)
 manifest=[]
 for p in sorted(base.rglob('*')):
  if p.is_file() and p.name!='SHA256SUMS':manifest.append(digest(p)+'  '+p.relative_to(base).as_posix())
 (base/'SHA256SUMS').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
 z=root/(folder+'_20261013.zip')
 with zipfile.ZipFile(z,'x',compression=zipfile.ZIP_DEFLATED) as f:
  for p in sorted(base.rglob('*')):
   if p.is_file():f.write(p,Path(folder)/p.relative_to(base))
 with zipfile.ZipFile(z) as f:
  assert f.testzip() is None
  assert sum(i.file_size for i in f.infolist())>0
 print(z.name,'bytes='+str(z.stat().st_size),'sha256='+digest(z))
(root/'SHA256SUMS').write_text('\n'.join(digest(p)+'  '+p.name for p in (root/'SUMMARY.md',root/'RESULTS.json',root/'FW升级测试_20261013.zip',root/'FW降级测试_20261013.zip'))+'\n',encoding='utf-8')
print('VERIFIED_ROUNDS='+str(len(rows)))