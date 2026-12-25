import datetime,hashlib,json,re,shutil,zipfile
from pathlib import Path
work=Path(__file__).parent
run=work/'captured_complete_run'/'ps3cli_item09_os_85_20261014_round2'
case=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\9、存储控制器功能测试')
rebuild=run/'cases'/'rebuild_physical_pull';restore=run/'restoration'
old=(work/'baseline_stdout.txt').read_text(encoding='utf-8').split('PD_BASELINE')[0]
final=(restore/'final_vds.txt').read_text()
assert re.findall(r'Number of Blocks\s*=\s*(\d+)',old)==re.findall(r'Number of Blocks\s*=\s*(\d+)',final)==['117187805184','78125203456']
assert re.findall(r'Strip Size\s*=\s*([^\n]+)',old)==re.findall(r'Strip Size\s*=\s*([^\n]+)',final)
for level in ['5','10']:assert re.search(r'\|\d+/\d+\s*\|RAID'+level+r'\s*\|Optl\s*\|',final)
finalpd=(restore/'final_pds.txt').read_text()
for entry in json.loads((case/'预检查'/'20261014_101643_host85'/'disk_map.json').read_text()):
 slot=entry['slot'];assert re.search(r'\|0:'+str(slot)+r'\s*\|\d+\s*\|Online\s*\|',finalpd)
 piece=finalpd.split(f'Drive /c1/e0/s{slot} - Detailed Information:',1)[1]
 assert re.search(r'SN\s*=\s*(\S+)',piece).group(1)==entry['serial']
for kind in ['bgi','init','cc','erase']:
 text=(restore/f'final_{kind}.txt').read_text()
 assert not re.search(r'\|In Progress',text)
assert re.search(r'PR Current State\s*\|Stopped',(restore/'final_patrol.txt').read_text())
assert re.search(r'\|RebuildRate\s*\|30%',(restore/'final_controller.txt').read_text())
def stable(text):
 return [s.strip() for s in text.splitlines() if re.match(r'^\s*\|(?:\d+/\d+|\d+:\d+)',s) or any(k in s for k in ['Strip Size','Number of Blocks','SCSI NAA ID','Write Cache (initial setting)','Disk Cache Policy'])]
assert stable((run/'baseline'/'18i_vds.txt').read_text())==stable((restore/'final_18i_vds.txt').read_text())
assert 'UBad' in (rebuild/'reinsert_fault_pd.txt').read_text()
assert re.search(r'\|1/1\s*\|RAID1\s*\|Dgrd',(rebuild/'reinsert_fault_vd.txt').read_text())
assert 'Not in Progress' in (rebuild/'reinsert_fault_rebuild.txt').read_text()
assert 'Drive Fault | Asserted' in (rebuild/'reinsert_fault_sel.txt').read_text()
report='''# Physical pull/reinsert rebuild test - host85 /c1 3260-10i

Verdict: FAIL for automatic rebuild after actual member pull/reinsert. Cause attribution was not investigated.

| Requirement | Observed result | Verdict |
|---|---|---|
| Member pull causes logical degradation | Operator pulled serialPPH9YBXP. Captured RAID1 v1=Dgrd; target absent | PASS |
| Reinsert starts normal rebuild | Same serial returned as UBad; RAID1 stayed Dgrd; Auto Rebuild=On; native target rebuild=Not in Progress | FAIL |
| PD and VD show rebuild running | No running rebuild state captured for this physical-pull window | FAIL/not established |
| SEL records rebuild | Actual insertion and Drive Fault events present; no new successful rebuild sequence established for this physical-pull window | FAIL/not established |
| Completion updates VD/PD info | Automatic completion not achieved | FAIL |

Key observations: pull captured2026-10-14T10:37:10+08:00; reinsert fault checked10:40:26+08:00. Native SEL timestamps remain verbatim:02:37:05 Drive Present Deasserted;02:38:31 Drive Present Asserted and Drive Fault Asserted. Prior02:31 rebuild events are from the earlier state-command tests and are excluded from this verdict.

Recovery: stopped this test's read-only monitor, disabled locate, removed the disposable RAID1/reservation RAID0, changed the authorized target to UGood. It then exposed a foreign RAID1 configuration, preserved in restoration/foreign_before_clear.txt and authorized_foreign_before_clear.txt. Cleared that foreign configuration within the already-authorized disk/data disposal scope and recreated original RAID5/RAID10 geometry. This recovery is separate from the failed automatic rebuild and does not turn it into PASS.

Restoration verified: RAID5 slots0-3,117187805184 blocks; RAID10 slots4-7,78125203456 blocks. Strip256KB, logical sectors512B, initialWriteBack/readAhead/default disk cache match baseline. Eight original disk serial/slot mappings are Online. Rebuild rate30%; locate off; patrol stopped; no active erase/BGI/init/CC. Independent18i VD/member/NAA baseline matches the final capture.

Limits: recreated VD IDs changed from2/3 to0/1 and NAA identifiers changed. Destroyed old data is not restored. AutoBGI is Off to avoid unrequested full-disk initialization; its original value was not captured, so exact restoration of that switch is not claimed. BMC Web screen verification remains Pending.
'''
for title,source in [('重建RAID功能测试',rebuild),('现场恢复',restore)]:
 target=case/title/'20261014_host85_OS'
 target.mkdir(parents=True,exist_ok=False)
 shutil.copytree(source,target/'raw')
 (target/'RESULT.md').write_text(report,encoding='utf-8')
 scripts=target/'脚本';scripts.mkdir()
 for name in ['monitor_physical_rebuild_85.sh','verify_operator_pull_ro.sh','verify_operator_reinsert_ro.sh','capture_reinsert_failure_ro.sh','restore_host85_layout.sh','restore_after_foreign_clear.sh']:shutil.copy2(work/name,scripts/name)
 manifests={str(p.relative_to(target)):hashlib.sha256(p.read_bytes()).hexdigest() for p in target.rglob('*') if p.is_file()}
 (target/'sha256.json').write_text(json.dumps(manifests,indent=2),encoding='utf-8')
 archive=target.parent/(target.name+'.zip')
 with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
  for p in target.rglob('*'):
   if p.is_file():z.write(p,str(p.relative_to(target)))
 with zipfile.ZipFile(archive) as z:assert z.testzip() is None
root=case/'RESULT.md';stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
shutil.copy2(root,root.with_name('RESULT.bak.'+stamp+'.md'))
text=root.read_text(encoding='utf-8')
text=text.replace('| Physical pull/reinsert rebuild | Pending operator action | Fixture ready; monitored separately |','| Physical pull/reinsert rebuild | FAIL | Actual pull caused Dgrd; reinserted serialPPH9YBXP returned UBad; automatic rebuild did not start. See rebuild subitem record |')
a=text.index('Current state:');b=text.index('\n\nAcceptance:',a)
text=text[:a]+'''Current state after recovery: original RAID5 slots0-3 and RAID10 slots4-7 geometry/capacity/cache restored and Optimal. All8 disks Online, rebuild rate30%, locate off, patrol and erase stopped. Recreated IDs are0/1 rather than original2/3; old data is not restored. AutoBGI Off prevents unrequested full-disk initialization; its original value was not captured. Physical-pull monitor stopped. Excluded18i configurations verified unchanged.'''+text[b:]
text+='\n\n## Physical rebuild final record\n\n'+report.split('\n\n',1)[1]
root.write_text(text,encoding='utf-8')
progress=Path(r'D:\working2\9月\zcode work space')/'20261014_raid10i_host85_OS_item09_result.md'
progress.write_text(text+'\n\nProject record: '+str(root)+'\nRaw capture: '+str(work/'captured_complete_run')+'\nRemote/localSHA256 matched; per-subitem ZIP CRC verified. Workbook unchanged.\n',encoding='utf-8')
print('REBUILD=FAIL_AUTOMATIC;RESTORE_CAPACITIES_MEMBERS_POLICIES=PASS;ALL8_ORIGINAL_SERIALS_ONLINE;18I_CONFIG=UNCHANGED;NO_ACTIVE_ERASE_PATROL_BGI_INIT_CC;RAW_SHA256_AND_ZIP_CRC=PASS;WORKBOOK=UNCHANGED')