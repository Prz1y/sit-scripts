import hashlib,json,re,shutil,zipfile
from pathlib import Path
work=Path(__file__).parent
run=work/'captured_short_run_final'/'ps3cli_item09_os_85_20261014_round2'
case=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\9、存储控制器功能测试')
raw=run/'cases'
results={}
for level in ['0','1','5','10','50']:
 folder=raw/f'raid{level}_create_modify_delete'
 create=(folder/'create_readback.txt').read_text();delete=(folder/'delete_readback.txt').read_text()
 assert re.search(r'\|\d+/\d+\s*\|RAID'+level+r'\s*\|Optl\s*\|',create)
 assert 'Description = VD not found' in delete
 params=[]
 for file in sorted(folder.glob('set_*.txt')):
  text=file.read_text();params.append({'operation':file.stem[4:],'command_status':'PASS' if re.search(r'Status\s*=\s*Success',text) else 'REJECTED','raw':str(file.relative_to(run))})
 results['RAID'+level]={'create':'PASS','delete':'PASS','parameters':params}
logical=(raw/'erase_logical'/'events.txt').read_text()
assert 'Erase completed on VD/DG 0/0' in logical
# Completion must be in the newly collected event sequence at the actual test time.
match=re.search(r'((?:[^\n]*\n){0,7})Event Description\s*: Erase completed on VD/DG 0/0',logical)
completion=match.group(0)
physical=(raw/'erase_physical'/'progress.txt').read_text()
assert '|In Progress' in physical
assert 'Not in Progress' in (raw/'erase_physical'/'stopped.txt').read_text()
assert 'PASS_WITH_FORCE' in (raw/'state_offline_online_reserved_members'/'result.txt').read_text()
assert '|In Progress' in (raw/'patrol_physical_logical_jbod'/'all_disk_progress.txt').read_text()
assert 'Not in Progress' in (raw/'patrol_physical_logical_jbod'/'jbod_progress.txt').read_text()
assert re.search(r'PR Current State\s*\|Stopped', (raw/'patrol_physical_logical_jbod'/'stopped.txt').read_text())
# Verify the excluded 18i configuration by stable VD and member properties.
def stable(text):
 return [line.strip() for line in text.splitlines() if re.match(r'^\s*\|(?:\d+/\d+|\d+:\d+)',line) or any(key in line for key in ['Strip Size','Number of Blocks','SCSI NAA ID','Write Cache (initial setting)','Disk Cache Policy'])]
assert stable((run/'baseline'/'18i_vds.txt').read_text())==stable((run/'18i_vds_after.txt').read_text())
summary='''# Item09 OS controller-function test, host85, 2026-10-14

Scope: OS ps3cli on /c1 3260-10i 4G, firmware2.7.0.22. Login subitem skipped by operator. Target system serial202511261. Data disposal explicitly authorized. 18i VD/member geometry and identifiers are unchanged in independent before/after snapshots.

| Function | Verdict | Evidence/limit |
|---|---|---|
| RAID0/1/5/10/50 create | PASS | Temporary1GB volumes, native success and Optimal readback |
| RAID0/1/5/10/50 delete | PASS | Native success and empty VD inventory; VD not found is the empty-query response |
| RAID parameters | PARTIAL | Name/write/read/disk cache/access/autobgi/hidden/emulation changes executed and readbacks retained. maxiosize128/Default rejected with Invalid command10300224. unmap=on rejected1040023e; captured drive capability reports Unmap Capable for VDs=No. No blanket all-parameter PASS |
| UGood/JBOD/GHS | PASS | Successful commands and matching PD readbacks |
| Offline/Online | PASS after corrected prerequisites | Initial attempts retained. Final fixture has no free replacement disks; Offline and online force succeeded and readbacks matched |
| Physical/logical/JBOD locate | PASS command function; actual LED Pending | Successful start/abort; physical indicator needs operator observation |
| Logical erase | PASS | Native Erase completed event for temporary1GB VD |
| Physical erase | PASS command function | Observed In Progress, successful abort, final Not in Progress. No full-media completion claim |
| Direct JBOD erase | FAIL for attempted JBOD-state workflow | Native rejection20a0021f. UG-prepared physical erase is separately PASS; it does not certify erasure while retaining JBOD |
| Configured-member patrol | PASS command function | Native start and actual member In Progress; stopped after observation |
| JBOD patrol | Pending/not established | JBOD target stayed Not in Progress during the captured patrol window |
| Physical pull/reinsert rebuild | Pending operator action | Fixture ready; monitored separately |
| Required BMC Web updates/related SEL | Pending combined verification | Native per-case SEL baselines/after snapshots retained. No Web observation or universal per-command SEL coverage claimed |

Current state: two temporary1GB VDs: v0 RAID0 reserves slots2-7 to prevent automatic spare replacement; v1 RAID1 uses slots0-1, nameITEM09_REBUILD. Slot0 serialPPH9YBXP is illuminated for operator pull. Rebuild rate temporarily1%; restore original30% after physical rebuild. Physical erase/patrol stopped. Original RAID5/RAID10 layout has not yet been restored; original data was authorized for destruction.

Acceptance: physical erase/patrol successful command plus observed running state, then stop, explicitly approved by operator. Rebuild requires real pull/reinsert and actual states, completion, BMC/SEL records. Successful command exit alone does not certify BMC updates or actual light effect.

After rebuild capture: restore RAID5 slots0-3 and RAID10 slots4-7, strip256KB, sector512, full original capacities and original cache policies; recreated IDs may change. No restoration of destroyed data is claimed.
'''
(run/'verified_summary.md').write_text(summary,encoding='utf-8')
(run/'verified_results.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
(run/'logical_erase_completion_excerpt.txt').write_text(completion,encoding='utf-8')
for title,names in [
 ('创建RAID功能测试',[f'raid{x}_create_modify_delete' for x in ['0','1','5','10','50']]),
 ('删除RAID功能测试',[f'raid{x}_create_modify_delete' for x in ['0','1','5','10','50']]),
 ('硬盘定位功能、状态设置功能测试',['states_ug_jbod_hs','state_offline_online','state_offline_online_force_retest','state_offline_online_reserved_members','locate_physical','locate_logical','locate_jbod','erase_logical','erase_jbod','erase_physical','patrol_physical_logical_jbod'])]:
 target=case/title/'20261014_host85_OS'
 target.mkdir(parents=True,exist_ok=False)
 for name in names:shutil.copytree(raw/name,target/name)
 shutil.copy2(run/'verified_summary.md',target/'RESULT.md')
 shutil.copy2(run/'verified_results.json',target/'verified_results.json')
 shutil.copy2(work/'item09_os_short.sh',target/'item09_os_short.sh')
 shutil.copy2(work/'state_reserved_and_rebuild_prepare.sh',target/'state_reserved_and_rebuild_prepare.sh')
 manifests={str(p.relative_to(target)):hashlib.sha256(p.read_bytes()).hexdigest() for p in target.rglob('*') if p.is_file()}
 (target/'sha256.json').write_text(json.dumps(manifests,indent=2),encoding='utf-8')
 archive=target.parent/(target.name+'.zip')
 with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
  for p in target.rglob('*'):
   if p.is_file():z.write(p,str(p.relative_to(target)))
 with zipfile.ZipFile(archive) as z:assert z.testzip() is None
shutil.copy2(run/'verified_summary.md',case/'RESULT.md')
shutil.copy2(work/'OS_PLAN.md',case/'预检查'/'OS_PLAN.md')
print('CREATE_DELETE=5_LEVELS_PASS;OFFLINE_ONLINE_FINAL=PASS;ERASE_PHYSICAL=START_STOP_PASS;ERASE_LOGICAL=NATIVE_COMPLETION;PATROL_CONFIGURED=START_STOP_PASS;18I_CONFIGURATION=UNCHANGED;PER_ITEM_ZIP_CRC=PASS')
print(completion)