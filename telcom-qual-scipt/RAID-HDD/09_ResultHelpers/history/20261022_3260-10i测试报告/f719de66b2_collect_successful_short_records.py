from pathlib import Path
import os,re,subprocess,tarfile,io,json,hashlib,shutil,zipfile
root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\7、存储控制器管理软件测试\存储控制器管理工具常用命令测试')
project=root.parent.parent;work=Path(r'D:\working2\9月\zcode work space\common_ps3cli_20261013')
pw=re.search(r"SSHPASS='([^']+)'",Path(r'D:\randomaistuff\.codex\AGENTS.md').read_text(encoding='utf-8')).group(1)
target=re.search(r'Target: ([0-9.]+)/',(project/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy();env['SSHPASS']=pw;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target]
for tag,remote in [('run1','/root/ps3cli_short_commands_20261013_1705'),('run2','/root/ps3cli_short_commands_20261013_1710')]:
 r=subprocess.run(ssh+['tar -C '+remote+' -czf - .'],capture_output=True,env=env,timeout=90);assert r.returncode==0
 (work/(tag+'.tar.gz')).write_bytes(r.stdout);out=work/(tag+'_raw');out.mkdir()
 with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
  for m in t.getmembers():
   p=Path(m.name);assert not p.is_absolute() and '..' not in p.parts
   if m.isfile():d=out/p;d.parent.mkdir(parents=True,exist_ok=True);d.write_bytes(t.extractfile(m).read())
first=work/'run1_raw';second=work/'run2_raw'
assert (second/'script_exit.txt').read_text().strip()=='0';assert (second/'restore_exit.txt').read_text().strip()=='0'
restored=(second/'restored_controller.txt').read_text();assert re.search(r'Controller Status\s*=\s*Optimal',restored)
assert re.search(r'Virtual Drives Count\s*=\s*4',restored);assert re.search(r'Physical Drives Count\s*=\s*12',restored)
old=(first/'backup/vds.txt').read_text();new=(second/'restored_vds.txt').read_text()
def layout(s):
 out={}
 for key,section in re.findall(r'/c1/v(\d+):\s*\n(.*?)(?=\s*/c1/v\d+:|\Z)',s,re.S):
  blocks=re.search(r'Number of Blocks\s*=\s*(\d+)',section)
  naa=re.search(r'SCSI NAA ID\s*=\s*(\S+)',section)
  rows=re.findall(r'^\s*\|\d+/\d+\s*\|RAID\d+.*$',section,re.M)
  out[key]={'blocks':int(blocks.group(1)),'naa':naa.group(1),'raid':re.search(r'\|RAID(\d+)\s*\|',rows[0]).group(1),'drives':re.findall(r'^\s*\|(65:\d+)\s*\|',section,re.M),'strip':re.search(r'Strip Size\s*=\s*(\S+)',section).group(1),'sector':re.search(r'Sector Size\s*=\s*(\S+)',section).group(1)}
 return out
before=layout(old);after=layout(new)
assert set(before)==set(after)=={'0','1','2','3'}
for key in before:
 for field in ('blocks','raid','drives','strip','sector'):assert before[key][field]==after[key][field],(key,field)
assert before['3']['naa']==after['3']['naa']
assert (first/'backup/autobgi.txt').read_text().split('VD Operation Status:')[1]==(second/'restored_autobgi.txt').read_text().split('VD Operation Status:')[1]
for op in ('bgi','init','cc'):
 rows=[x for x in (second/('restored_'+op+'.txt')).read_text().splitlines() if re.match(r'^\s*\|\d',x)]
 assert all('Not in Progress' in x for x in rows)
items=[]
patterns={
 'raid0_create_delete':r'add vd r0 .*size=1GB', 'raid1_create_delete':r'add vd r1 .*size=1GB', 'raid5_create_delete':r'add vd r5 .*size=1GB', 'raid10_create_delete':r'add vd r10 .*size=1GB', 'raid50_create_delete':r'add vd r50 .*size=1GB',
 'locate_physical':r'/e65 /s4 start locate', 'locate_logical':r'/v0 start locate', 'locate_jbod':r'/e65 /s7 start locate', 'disk_ug_jbod':r'/e65 /s7 set jbod', 'disk_set_ug':r'/e65 /s7 set good force', 'disk_hotspare':r'/e65 /s6 add hotsparedrive'}
for source in (first,second):
 terminal=(source/'terminal_raw.txt').read_bytes().decode('utf-8',errors='strict')
 for d in sorted((source/'success').iterdir()):
  if d.name not in patterns:continue
  dest=root/d.name;shutil.copytree(d,dest)
  marker='CASE_PASS='+d.name;end=terminal.index(marker)+len(marker)
  if end<len(terminal) and terminal[end]=='\n':end+=1
  starts=[m.start() for m in re.finditer(r'^\[[^\n]+\] COMMAND=[^\n]+',terminal[:end],re.M) if re.search(patterns[d.name],m.group())]
  assert starts;raw_piece=terminal[starts[-1]:end].encode('utf-8')
  assert raw_piece in (source/'terminal_raw.txt').read_bytes()
  assert b'Status      = Failure' not in raw_piece
  (dest/'terminal_original_segment.txt').write_bytes(raw_piece)
  before_sel=(d/'sel_before.txt').read_text().splitlines();after_sel=(d/'sel_after.txt').read_text().splitlines()
  added=[x for x in after_sel if x not in before_sel]
  item={'case':d.name,'os_command_result':'PASS','bmc_web':'OPERATOR_CHECK','sel_added_records':len(added),'sel_records':added,'source_terminal':source.name,'raw_output_bytes':len(raw_piece)}
  (dest/'RESULT.json').write_text(json.dumps(item,indent=2),encoding='utf-8');items.append(item)
assert len(items)==11
restore=root/'现场恢复';restore.mkdir()
for name in ('restored_controller.txt','restored_vds.txt','restored_autobgi.txt','restored_bgi.txt','restored_init.txt','restored_cc.txt','lsblk_final.txt','sel_final.txt','restore_exit.txt'):shutil.copy2(second/name,restore/name)
result={'delivered_os_success_records':items,'count':11,'raid_levels_pass':['0','1','5','10','50'],'disk_states_pass':['UGood','JBOD','GHS'],'locate_command_types_pass':['physical','virtual','JBOD'],'not_in_success_records':['Online','Offline'],'not_executed_long_items':['erase','patrolread'],'bmc_web_and_required_related_sel_verification':'OPERATOR_CHECK','restoration':'PASS','restored_vds':4,'restored_pds':12,'raid10_original_naa_unchanged':True,'original_data_integrity':'NOT_VERIFIED'}
(root/'RESULTS.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
(root/'RESULT.md').write_text('''# OS ps3cli short common-command success records

Scope: operator-requested short OS commands only. BMC web verification is handled by the operator. Erase and patrol-read were not started; they will use separate disks in a later task.

| Completed successful OS command group | Result |
|---|---|
| RAID0 creation and deletion, 1GB temporary VD | PASS |
| RAID1 creation and deletion, 1GB temporary VD | PASS |
| RAID5 creation and deletion, 1GB temporary VD | PASS |
| RAID10 creation and deletion, 1GB temporary VD, PdPerArray=2 | PASS |
| RAID50 creation and deletion, 1GB temporary VD, two 3-drive arrays | PASS |
| UGood/JBOD state setting and return to UGood | PASS |
| Global hotspare add/delete, GHS/UGood readback | PASS |
| Physical-drive locate start/abort | PASS (CLI command function) |
| Virtual-drive locate start/abort | PASS (CLI command function) |
| JBOD-drive locate start/abort | PASS (CLI command function) |

There are 11 per-command-group successful records because UGood/JBOD state operations are captured separately. Each has native CLI output/readback and actual before/after SEL records. Online/Offline did not produce a verified successful state pair and are not included in this success delivery. This does not claim the full original common-command case passed.

## Raw terminal evidence

terminal_original_segment.txt in each record is an exact byte-preserving contiguous excerpt from the actual remote terminal transcript covering that successful group. It has not been rewritten or fabricated. Per-command native output and state readback files are also retained. Full sessions and excluded attempts remain in the working archive outside this test directory, per operator scope.

## BMC ownership and scope limits

BMC web storage updates and the required related SEL events must be checked by the operator. Native SEL snapshots and actual added-entry counts are included; no Web screenshot or event was invented. Locate PASS covers native start/abort return status; the operator owns Web/physical-light validation.

## Site restoration

Controller Optimal; four VDs and twelve physical disks restored. Original RAID0/1/5 capacities, drive groups, 64KB strip, 512-byte sectors and cache settings are recreated; original RAID10 was retained throughout and its SCSI NAA ID remains unchanged. AutoBGI policies match the original On/Off/On/Off values, and BGI/INIT/CC are Not in Progress at final capture. Original data integrity on recreated arrays was not verified or claimed restored.

Execution scripts are in 脚本. The consolidated success-only script contains the individually verified successful operations; its complete combined sequence was syntax-checked, not rerun. Original executed working scripts are retained outside delivery.
''',encoding='utf-8')
print('DELIVERED_OS_SUCCESS_GROUPS='+str(len(items)))
print('SEL_ADDED_COUNTS='+json.dumps({x['case']:x['sel_added_records'] for x in items}))
print('RESTORATION_VERIFIED=4_VDS_12_PDS; RAID10_ORIGINAL_ID_RETAINED; NO_ACTIVE_BACKGROUND_OPERATIONS')