from pathlib import Path
import subprocess,tarfile,shutil,json,zipfile,hashlib
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy();environment['SSHPASS']=password;environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
work=Path(__file__).parent;case=root.parent;common=case.parent
r=subprocess.run(ssh+['tar -C /root/ps3cli_jbod_prerequisite_20261014 -czf - .'],env=environment,capture_output=True,timeout=45);r.check_returncode()
a=work/'jbod_prerequisite_native.tar.gz';a.write_bytes(r.stdout);raw=work/'jbod_prerequisite_native';raw.mkdir(exist_ok=True)
with tarfile.open(a) as tf:
 for m in tf.getmembers():
  if m.name.startswith('/') or '..' in Path(m.name).parts or not(m.isfile() or m.isdir()):raise ValueError(m.name)
 tf.extractall(raw)
backup=work/'delivery_backup_jbod_prerequisite_20261014';backup.mkdir(exist_ok=True)
for p in [case/'RESULT.md',case/'RESULTS.json',common/'RESULT.md']:
 dest=backup/p.relative_to(common);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,dest)
dest=case/'erase_jbod_prepared';dest.mkdir(exist_ok=True)
shutil.copy2(raw/'terminal_raw.txt',dest/'terminal_original_output.txt');shutil.copy2(raw/'sel_after.txt',dest/'sel_after.txt')
for p in (raw/'work').glob('*.txt'):shutil.copy2(p,dest/p.name)
(dest/'RESULT.md').write_text('Result: PASS for the operator-approved command-function criterion. Target /c1/e65/s7, DID26, serial69HYP15E, WUH722424ALE604 24TB. Verified sequence: JBOD -> set good force -> UGood -> start erase simple (Success) -> In Progress -> abort erase (Success) -> Not in Progress -> JBOD (verified). Actual erase starts only after transition to UGood. This verifies erasure of the original passthrough drive using the tested preparation workflow, not full-media completion or erasure while retaining JBOD state. Final slot7 returned to UGood for the pending original RAID1 restoration. Slot6 full erase was not aborted by this script.\n',encoding='utf-8')
p=case/'RESULT.md';s=p.read_text(encoding='utf-8');s+='\n## Corrected JBOD erase prerequisite and successful retest\n\nThe prior20a0021f rejected attempt was a state-dependent operation rejection, not evidence of unconditional lack of support. The original JBOD drive was changed to UGood using set good force, then native erase start returned Success and was observed In Progress. Abort and transition back to JBOD also succeeded. This prepared former-JBOD erasure workflow is PASS under the operator-approved command-function criterion; evidence is in erase_jbod_prepared. Erasure while retaining JBOD state is not claimed. Remaining unverified functions: Online/Offline state pair, JBOD patrol, and actual locate light effects. Slot7 is finally UGood for pending RAID1 restoration.\n';p.write_text(s,encoding='utf-8')
p=case/'RESULTS.json';d=json.loads(p.read_text(encoding='utf-8'));d['former_jbod_erase_prepared']='PASS';d['former_jbod_erase_prerequisite']='JBOD_TO_UGOOD_VIA_SET_GOOD_FORCE';d['remaining_item_attempts']['jbod_erase']='PASS_PREPARED_UGOOD_WORKFLOW';d['remaining_item_attempts']['jbod_mode_erase']='REJECTED_STATE_DEPENDENT';d['unverified_coverage']=['Online/Offline','JBOD patrol','BMC Web/physical locate validation'];p.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
p=common/'RESULT.md';s=p.read_text(encoding='utf-8');s+='\nCorrection and retest 2026-10-14 09:25:54: former-JBOD drive erase preparation workflow PASS (JBOD -> UGood -> actual erase In Progress -> abort -> JBOD). Final slot7 restored UGood for pending RAID1 recovery. Original rejection does not prove unconditional lack of erase support. Native output and execution script retained.\n';p.write_text(s,encoding='utf-8')
zpath=common/'存储控制器管理工具常用命令测试_PASS_20261014.zip';shutil.copy2(zpath,backup/zpath.name)
with zipfile.ZipFile(zpath,'w',zipfile.ZIP_DEFLATED) as z:
 for p in case.rglob('*'):
  if p.is_file():z.write(p,p.relative_to(case))
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 for p in case.rglob('*'):
  if p.is_file():assert hashlib.sha256(z.read(p.relative_to(case).as_posix())).digest()==hashlib.sha256(p.read_bytes()).digest()
print('PREPARED_JBOD_ERASE=PASS; ORIGINAL_OUTPUT_ARCHIVED; ZIP_CRC_AND_PER_FILE_SHA256=PASS')