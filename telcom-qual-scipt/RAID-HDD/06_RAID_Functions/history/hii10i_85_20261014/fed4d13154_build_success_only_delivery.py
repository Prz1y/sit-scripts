import hashlib,json,re,shutil,zipfile,sys
from pathlib import Path
work=Path(__file__).parent
case=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\9、存储控制器功能测试')
short=work/'captured_complete_run'/'ps3cli_item09_os_85_20261014_round2'/'cases'
spare=work/'captured_hotspare_restored'/'ps3cli_item09_spare_85_20261014_1053'
rest=spare/'restoration'
old=(work/'baseline_stdout.txt').read_text().split('PD_BASELINE')[0]
final=(rest/'final_vds.txt').read_text()
assert re.findall(r'Number of Blocks\s*=\s*(\d+)',old)==re.findall(r'Number of Blocks\s*=\s*(\d+)',final)==['117187805184','78125203456']
assert re.search(r'\|0/0\s*\|RAID5\s*\|Optl',final)
assert re.search(r'\|1/1\s*\|RAID10\s*\|Optl',final)
pds=(rest/'final_pds.txt').read_text()
for slot in range(8):assert re.search(r'\|0:'+str(slot)+r'\s*\|\d+\s*\|Online',pds)
for kind in ['bgi','init','cc','erase']:assert not re.search(r'\|In Progress',(rest/f'final_{kind}.txt').read_text())
assert re.search(r'PR Current State\s*\|Stopped',(rest/'final_patrol.txt').read_text())
assert re.search(r'\|RebuildRate\s*\|30%',(rest/'final_controller.txt').read_text())
def stable(text):
 return [s.strip() for s in text.splitlines() if re.match(r'^\s*\|(?:\d+/\d+|\d+:\d+)',s) or any(k in s for k in ['Strip Size','Number of Blocks','SCSI NAA ID','Write Cache (initial setting)','Disk Cache Policy'])]
assert stable((spare/'baseline'/'18i_vds.txt').read_text())==stable((rest/'final_18i_vds.txt').read_text())
def success(p):return bool(re.search(r'^\s*Status\s*=\s*Success',p.read_text(),re.M))
def copy_success(source,target):
 assert source.is_file() and success(source),source
 target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
def commands(source,names,target):
 text=(source/'terminal_raw.txt').read_text() if (source/'terminal_raw.txt').exists() else ''
 # Individual records are the delivered command evidence; this list is not executed.
 lines=['#!/bin/bash','# Executed command fragments only. Prepare the documented fixture before replay.']
 if text:
  for line in text.splitlines():
   if 'COMMAND=ps3cli ' in line:lines.append(line.split('COMMAND=',1)[1])
 if len(lines)>2:(target/'executed_commands.sh').write_text('\n'.join(lines)+'\n',encoding='utf-8')
if '--finalize' not in sys.argv:
 outputs=[]
 for title,kind in [('创建RAID功能测试','create'),('删除RAID功能测试','delete')]:
  target=case/title/'20261014_host85_OS';target.mkdir(parents=True,exist_ok=False)
  for level in ['0','1','5','10','50']:
   source=short/f'raid{level}_create_modify_delete';dest=target/f'RAID{level}';dest.mkdir()
   if kind=='create':
    for filename in ['create.txt','create_readback.txt']:copy_success(source/filename,dest/filename)
    params=dest/'successful_parameters';params.mkdir()
    for p in sorted(source.glob('set_*.txt')):
     if success(p):
      copy_success(p,params/p.name)
      read=source/('readback_'+p.stem[4:]+'.txt')
      copy_success(read,params/read.name)
   else:
    copy_success(source/'delete.txt',dest/'delete.txt')
    empty=(source/'delete_readback.txt').read_text();assert 'Description = VD not found' in empty
    shutil.copy2(source/'delete_readback.txt',dest/'empty_inventory_readback.txt')
   (dest/'RESULT.md').write_text(f'# RAID{level} {kind}\n\nVerdict: PASS. Native command and state readback are retained. '+('Only successful parameter commands/readbacks are included.' if kind=='create' else 'The VD not found response confirms the empty VD inventory after deletion.')+'\n',encoding='utf-8')
  (target/'RESULT.md').write_text(f'# RAID {kind} successful records\n\nVerdict: PASS for RAID0/1/5/10/50 {kind}. Only verified successful operations and supporting native readbacks are delivered.\n',encoding='utf-8');outputs.append(target)
 state=case/'硬盘定位功能、状态设置功能测试'/'20261014_host85_OS';state.mkdir(parents=True,exist_ok=False)
 groups={
  'UG_JBOD_HS':('states_ug_jbod_hs',['jbod','readback_jbod','good','readback_good','hs','readback_hs','remove_hs','readback_remove_hs']),
  'Offline_Online':('state_offline_online_reserved_members',['offline','offline_readback','offline_volume','online_force','online_readback','online_volume']),
  'locate_physical':('locate_physical',['start','stop','readback']),
  'locate_logical':('locate_logical',['start','stop','readback']),
  'locate_JBOD':('locate_jbod',['start','stop','readback']),
  'erase_logical':('erase_logical',['start','progress']),
  'erase_physical':('erase_physical',['start','progress','stop','stopped']),
  'patrol_configured_member':('patrol_physical_logical_jbod',['start','controller_progress','all_disk_progress','stop','stopped','all_disks_stopped'])}
 for label,(folder,files) in groups.items():
  dest=state/label;dest.mkdir()
  for name in files:copy_success(short/folder/(name+'.txt'),dest/(name+'.txt'))
  scope='command execution and native readback'
  if label.startswith('locate'):scope='native start/abort command function'
  elif label=='erase_physical':scope='successful start, observed In Progress, successful abort and stopped readback, per operator criterion'
  elif label=='patrol_configured_member':scope='successful start and actual configured-member In Progress, then stopped, per operator criterion'
  elif label=='erase_logical':
   events=(short/folder/'events.txt').read_text();blocks=re.split(r'(?=SeqNum\s*:)',events)
   completed=[b for b in blocks if 'Time                         : 2026-10-14 02:28:11' in b and 'Erase completed on VD/DG 0/0' in b];assert completed
   (dest/'completion_event.txt').write_text('\n'.join(completed),encoding='utf-8');scope='temporary1GB logical erase, verified native completion event'
  (dest/'RESULT.md').write_text('# '+label+'\n\nVerdict: PASS for '+scope+'.\n',encoding='utf-8')
 (state/'RESULT.md').write_text('# Successful OS state/locate/erase/patrol records\n\nVerdict: PASS for the explicitly documented scope in each subfolder. Locate covers native command function. Physical erase/patrol use the operator-approved start/running-state/stop criterion.\n',encoding='utf-8');outputs.append(state)
 rebuild=case/'重建RAID功能测试'/'20261014_host85_热备重测';rebuild.mkdir(parents=True,exist_ok=False)
 source=spare/'rebuild';raw=rebuild/'原始记录';raw.mkdir()
 for name in ['before_vd','before_target','before_spare','pull_detected','degraded_state','rebuild_running','completed_state','final_vd','final_spare_member','sel_before','sel_after','start','end','result']:shutil.copy2(source/(name+'.txt'),raw/(name+'.txt'))
 before=(source/'sel_before.txt').read_text().splitlines();after=(source/'sel_after.txt').read_text().splitlines();added=[s for s in after if s not in before]
 assert any('Rebuild In Progress | Asserted' in s for s in added) and any('Rebuild In Progress | Deasserted' in s for s in added)
 (raw/'sel_added.txt').write_text('\n'.join(added)+'\n',encoding='utf-8')
 events=(source/'controller_events_after.txt').read_text();blocks=re.split(r'(?=SeqNum\s*:)',events)
 selected=[b for b in blocks if re.search(r'Time\s*:\s*2026-10-14 02:(58|59):',b) and re.search(r'Event Description\s*:.*[Rr]ebuild',b)]
 (raw/'native_rebuild_events.txt').write_text('\n'.join(selected),encoding='utf-8')
 scripts=rebuild/'脚本';scripts.mkdir()
 for name in ['prepare_hot_spare_retest_85.sh','monitor_hot_spare_rebuild_85.sh']:shutil.copy2(work/name,scripts/name)
 (rebuild/'RESULT.md').write_text('''# Configured hot-spare automatic rebuild
 
 Verdict: PASS for OS automatic rebuild, final volume/member updates and SEL start/end evidence.
 
 | Check | Actual result |
 |---|---|
 | Prerequisite | /c1/e0/s2 verified GHS; temporary16GB RAID1 uses0:0-1 |
 | Member removal | Operator pulled serialPPH9YBXP; RAID1 became Dgrd |
 | Automatic replacement | Configured hot spare0:2 changed GHS to Rebuild without manual start |
 | Running state | PD0:2=Rebuild, native In Progress captured0% and53%; VD remained Dgrd |
 | Completion | 2026-10-14T10:59:54+08:00: RAID1 Optimal, member0:2 Online, rebuild Not in Progress |
 | SEL | New BPDISK11_Status Rebuild In Progress Asserted02:58:56 and Deasserted02:59:56 |
 
 Original disk was reinserted and original RAID5/RAID10 geometry/capacity/cache restored. Eight original disks are Online; rate30%, locate off, erase/patrol stopped. Evidence is in the separate successful restoration record. Native OS/SEL observations define this delivered scope.
 ''',encoding='utf-8');outputs.append(rebuild)
 recovery=case/'现场恢复'/'20261014_host85_OS';recovery.mkdir(parents=True,exist_ok=False)
 for name in ['final_vds','final_pds','final_controller','final_bgi','final_init','final_cc','final_erase','final_patrol','final_autobgi']:copy_success(rest/(name+'.txt'),recovery/(name+'.txt'))
 shutil.copy2(rest/'final_18i_vds.txt',recovery/'18i_final_vds.txt')
 (recovery/'RESULT.md').write_text('''# Successful site restoration
 
 Verdict: PASS for restored geometry, member mapping, capacities and captured policies.
 RAID5 slots0-3:117187805184 blocks,60000156254208 bytes. RAID10 slots4-7:78125203456 blocks,40000104169472 bytes. Both Optimal, strip256KB, sector512B, initialWriteBack/readAhead/default disk cache. All8 disks Online. Rebuild rate30%; locate aborted; erase/patrol/BGI/init/CC inactive. Excluded18i VD/member/NAA configuration unchanged.
 Recreated VD IDs0/1 and identifiers may differ from the original; destroyed data is not restored. AutoBGI=Off to prevent unrequested full-disk initialization.
 ''',encoding='utf-8');outputs.append(recovery)
 index='''# Item09 successful OS test records - host85
 
 Delivery scope: only verified successful OS operations and explicitly stated command-function acceptance. First login subitem was skipped by operator. This delivery does not certify every original test-case subcondition.
 
 | Delivered operation | Result |
 |---|---|
 | RAID0/1/5/10/50 creation | PASS |
 | Successfully executed RAID parameter changes | PASS for retained commands/readbacks |
 | RAID0/1/5/10/50 deletion | PASS |
 | UGood/JBOD/GHS and Offline/Online force | PASS |
 | Physical/logical/JBOD locate start/abort | PASS command function |
 | Temporary logical erase | PASS, native completion |
 | Physical erase start/running/stop | PASS under approved command-function criterion |
 | Configured-member patrol start/running/stop | PASS under approved command-function criterion |
 | Configured hot-spare automatic rebuild | PASS OS/SEL, observed running and final completion |
 | Site restoration | PASS for documented geometry/policies/current states |
 
 Current: original RAID5/RAID10 restored and Optimal,8 disks Online,rate30%,locate off,erase/patrol stopped. AutoBGI Off. Native records, relevant scripts, per-subitem SHA256 and separate ZIP packages are retained. Unselected records are outside delivery in a reversible backup. Workbook unchanged.
 '''
 (case/'RESULT.md').write_text(index,encoding='utf-8')
else:
 outputs=[case/'创建RAID功能测试'/'20261014_host85_OS',case/'删除RAID功能测试'/'20261014_host85_OS',case/'硬盘定位功能、状态设置功能测试'/'20261014_host85_OS',case/'重建RAID功能测试'/'20261014_host85_热备重测',case/'现场恢复'/'20261014_host85_OS']
counts=[]
for target in outputs:
 manifest={str(p.relative_to(target)):hashlib.sha256(p.read_bytes()).hexdigest() for p in target.rglob('*') if p.is_file() and p != target/'sha256.json'}
 (target/'sha256.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
 archive=target.parent/(target.name+'.zip')
 with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
  for p in target.rglob('*'):
   if p.is_file():z.write(p,str(p.relative_to(target)))
 with zipfile.ZipFile(archive) as z:
  assert z.testzip() is None
  for name,digest in manifest.items():assert hashlib.sha256(z.read(name.replace('\\','/'))).hexdigest()==digest
 counts.append({'item':target.parent.name,'files':len(manifest)+1,'zip_bytes':archive.stat().st_size})
for p in case.rglob('RESULT.md'):
 assert not re.search(r'\bFAIL\b|\bPending\b|\bPARTIAL\b',p.read_text()),p
(work/'success_only_delivery_verified.json').write_text(json.dumps({'restoration':'verified','scope':'item09 only','outputs':counts,'backup':str(work/'success_only_backup_20261014_1105'),'zip_crc_and_sha256':'PASS'},ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(counts,ensure_ascii=False));print('SUCCESS_ONLY_REPORTS=VERIFIED;RESTORATION=VERIFIED;ZIP_CRC_SHA256=PASS;WORKBOOK=UNCHANGED')