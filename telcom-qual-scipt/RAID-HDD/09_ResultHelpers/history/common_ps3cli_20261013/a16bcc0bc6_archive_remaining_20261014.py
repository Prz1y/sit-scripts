from pathlib import Path
import subprocess,tarfile,shutil,zipfile,hashlib,json
src=Path(__file__).with_name('remote_common.py').read_text(encoding='utf-8');exec(src.split('source=root/sys.argv[1]')[0])
environment=os.environ.copy();environment['SSHPASS']=password;environment['WSLENV']=environment.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
work=Path(__file__).parent
r=subprocess.run(ssh+['tar -C /root/ps3cli_remaining_20261014 -czf - .'],env=environment,capture_output=True,timeout=60);r.check_returncode()
archive=work/'remaining_native_20261014.tar.gz';archive.write_bytes(r.stdout)
raw=work/'remaining_native_20261014';raw.mkdir(exist_ok=True)
with tarfile.open(archive) as tf:
 for m in tf.getmembers():
  if m.name.startswith('/') or '..' in Path(m.name).parts or not(m.isfile() or m.isdir()):raise ValueError(m.name)
 tf.extractall(raw)
case=root.parent;common=case.parent;backup=work/'delivery_backup_remaining_20261014';backup.mkdir(exist_ok=True)
for p in [case/'RESULT.md',case/'RESULTS.json',case/'CURRENT_STATE.md',case/'长项运行状态/STATUS.md',common/'RESULT.md']:
 if p.exists():
  dest=backup/p.relative_to(common);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,dest)
sel=case/'SEL日志验证';sel.mkdir(exist_ok=True)
shutil.copy2(raw/'before/sel.txt',sel/'sel_before.txt');shutil.copy2(raw/'after/sel.txt',sel/'sel_after.txt')
before=(raw/'before/sel.txt').read_bytes();after=(raw/'after/sel.txt').read_bytes()
added=[line for line in after.splitlines(keepends=True) if line not in before.splitlines(keepends=True)]
(sel/'sel_added_original.txt').write_bytes(b''.join(added))
assert len(added)==2 and all(b'Rebuild In Progress' in line for line in added)
(sel/'RESULT.md').write_text('Result: PASS for the operator-approved criterion that real SEL records are present. Two new actual entries: 0x6 at 2026-10-14 09:07:16 BPDISK6_Status Rebuild In Progress Asserted; 0x7 at 09:08:26 Deasserted. These are the automatic RAID5 replacement/rebuild events during the state-setting test. No claim is made that every management command creates its own SEL event. Exact original before/after and added lines are retained.\n',encoding='utf-8')
restoration=case/'现场恢复';restoration.mkdir(exist_ok=True)
for source in [raw/'restoration_terminal_raw.txt',raw/'final_terminal_raw.txt']:
 shutil.copy2(source,restoration/('remaining_'+source.name))
for name in ['vds','pds','patrol','patrol_options','bgi','init','cc','slot7']:
 shutil.copy2(raw/'after'/f'{name}.txt',restoration/f'{name}_20261014_0910.txt')
(restoration/'remaining_test_restoration.md').write_text('2026-10-14 09:10:32 +08:00: RAID0/RAID5/RAID10 Optimal; slot7 restored to UGood; patrol stopped and MaxConcurrentPd restored to4. The state test changed slot11 to UGood and the controller automatically assigned slot7 to RAID5 rebuild. That rebuild was stopped and RAID5 was recreated with the original slots8-11, size67053GB, WT/NoRA/diskcacheoff, strip64KB, sector512B, AutoBGI=On. Original RAID0/RAID10 retained. Recreated metadata does not restore old data. Slot6 physical erase remained In Progress and its sole tmux monitor was verified active. RAID1 remains absent until that erase completes.\n',encoding='utf-8')
# Preserve failed attempts and executed scripts outside success-only delivery.
excluded=work/'excluded_delivery_files';excluded.mkdir(exist_ok=True)
for name in ['test_online_offline_20261014.sh','test_jbod_commands_20261014.sh','jbod_sanitize_and_patrol_area_20261014.sh','inspect_restore_and_jbod_help.sh']:
 p=root/name
 if p.exists():shutil.move(str(p),str(excluded/name))
result=case/'RESULT.md';s=result.read_text(encoding='utf-8');s+='\n## Remaining-item execution on 2026-10-14\n\nSEL record presence: PASS under the revised operator criterion; two actual rebuild asserted/deasserted entries are in SEL日志验证. Online/Offline and JBOD erase/patrol were executed but no successful coverage was established: Offline returned Success while actual state became UGood; Online returned20100246. JBOD erase returned20a0021f, sanitize overwrite returned1040023a; JBOD patrol remained Not in Progress while all configured members ran with concurrency12. Failed attempts are preserved in the external working archive and are excluded from this success-only delivery. Actual locate light verification remains deferred. The scoped PASS does not claim these missing functions succeeded.\n'
result.write_text(s,encoding='utf-8')
for p in [case/'CURRENT_STATE.md',case/'长项运行状态/STATUS.md']:
 s=p.read_text(encoding='utf-8');s+='\nUpdate 2026-10-14 09:10:32 +08:00: remaining-item tests finished; RAID5 recreated with original geometry after automatic replacement during Offline testing; RAID0/RAID5/RAID10 Optimal. Slot7 is UGood, patrol stopped, concurrency4 restored. Slot6 erase continues (tool rounded0%, ETA23h) and tmux monitor remains active. Two actual SEL rebuild events collected. No JBOD erase/sanitize started.\n';p.write_text(s,encoding='utf-8')
p=case/'RESULTS.json';d=json.loads(p.read_text(encoding='utf-8'));d['sel_record_presence']='PASS';d['sel_added_records_20261014']=[{'id':'0x6','time':'2026-10-14T09:07:16+08:00','event':'BPDISK6_Status Rebuild In Progress Asserted'},{'id':'0x7','time':'2026-10-14T09:08:26+08:00','event':'BPDISK6_Status Rebuild In Progress Deasserted'}]
d['remaining_item_attempts']={'online_offline':'NO_SUCCESSFUL_PAIR','jbod_erase':'REJECTED_20a0021f','jbod_sanitize':'REJECTED_1040023a','jbod_patrol':'NOT_IN_PROGRESS','locate_light':'DEFERRED','failure_archive':'outside_delivery'};p.write_text(json.dumps(d,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
p=common/'RESULT.md';s=p.read_text(encoding='utf-8');s+='\n2026-10-14 remaining-item update: real SEL record presence PASS (two rebuild assert/deassert events). Online/Offline and JBOD erase/patrol attempted without successful coverage. Locate light effects deferred. Final RAID5 geometry restored, slot7 UGood, patrol stopped; slot6 erase continues. Details and original successful SEL evidence are in the corresponding common-command subfolders.\n';p.write_text(s,encoding='utf-8')
zip_path=common/'存储控制器管理工具常用命令测试_PASS_20261014.zip'
if zip_path.exists():shutil.copy2(zip_path,backup/zip_path.name)
with zipfile.ZipFile(zip_path,'w',zipfile.ZIP_DEFLATED) as z:
 for p in case.rglob('*'):
  if p.is_file():z.write(p,p.relative_to(case))
with zipfile.ZipFile(zip_path) as z:
 assert z.testzip() is None
 for p in case.rglob('*'):
  if p.is_file():assert hashlib.sha256(z.read(p.relative_to(case).as_posix())).digest()==hashlib.sha256(p.read_bytes()).digest()
(work/'HANDOFF_REMAINING_20261014.md').write_text('Latest: 09:10:32, slot6 still erasing, monitor ps3cli_erase_only_20261014 active; slot7 UGood so scheduled RAID1 restoration remains possible. RAID5 recreated due Offline causing UGood and autorebuild adopting slot7. No valid Online/Offline pair; JBOD erase/sanitize rejected; controller patrol excluded JBOD even concurrency12. Max concurrency restored4, patrol stopped. SEL actual entries6/7 delivered. Failed attempts preserved in remaining_native_20261014 and excluded scripts. Final locate lamp effects still deferred.\n',encoding='utf-8')
print('ARCHIVE_SUCCESS; SEL_ADDED_RECORDS=2; ZIP_CRC_AND_PER_FILE_SHA256=PASS')