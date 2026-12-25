from pathlib import Path
import json,re,hashlib,shutil,zipfile,importlib.util
root=Path(__file__).parent.parent
backup=root/'预检查'/'initial_precheck_reports';backup.mkdir(exist_ok=True)
for p in (root/'RESULT.md',root/'FW升级测试'/'RESULT.md',root/'FW降级测试'/'RESULT.md'):
 out=backup/p.relative_to(root);out.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,out)
final=root/'预检查'/'restoration_raw'
controller=(final/'controller_restored.txt').read_text()
disk=(final/'disk_restored.txt').read_text()
assert re.search(r'Controller Status\s*=\s*Optimal',controller)
assert re.search(r'Virtual Drives Count\s*=\s*4',controller)
assert re.search(r'Physical Drives Count\s*=\s*12',controller)
assert len(re.findall(r'^\s*\|\d+/\d+\s*\|RAID\d+\s*\|Optl',controller,re.M))==4
assert re.search(r'Firmware Revision\s*=\s*LVGAWHA2',disk)
assert re.search(r'\|65:6\s*\|25\s*\|Online\s*\|1\s*\|',disk)
for key in ('Media Error Count','Other Error Count','Predictive Failure Count'):
 assert re.search(re.escape(key)+r'\s*=\s*0\b',disk)
spec=importlib.util.spec_from_file_location('smart',Path(__file__).with_name('decode_smart.py'));smartmod=importlib.util.module_from_spec(spec);spec.loader.exec_module(smartmod)
before=smartmod.decode((root/'预检查'/'attempt_mode7'/'raw'/'downgrade01'/'smart_before.txt').read_text())
after=smartmod.decode((final/'smart_restored.txt').read_text())
error_ids=['5','184','188','196','197','198','199']
smart_checks={key:before['attributes'][key]['raw']==after['attributes'][key]['raw'] for key in error_ids}
assert all(smart_checks.values())
full=json.loads((final/'smartctl_final_jbod.json').read_text())
assert full['smart_status']['passed'] and full['ata_smart_error_log']['extended']['count']==0
assert full['ata_smart_self_test_log']['extended']['error_count_total']==0
assert (root/'预检查'/'attempt_mode7'/'raw'/'downgrade01'/'sel_before.txt').read_bytes()==(final/'sel_final.txt').read_bytes()
paths=[root/'预检查'/'attempt_mode7'/'raw'/'downgrade01'/'download.txt',root/'预检查'/'attempt_modeE'/'raw'/'downgrade01'/'download.txt',root/'预检查'/'attempt_jbod_raw'/'downgrade01'/'download.txt',root/'预检查'/'jbod_small_chunk_download_20261013.txt']
methods=['RAID1 member, mode=7','RAID1 member, mode=E offline activatenow','JBOD, mode=7','JBOD, mode=7 chunksize=1']
for p in paths:assert '18100243' in p.read_text() and 'SCSI command failed' in p.read_text()
result={'overall':'FAIL','downgrade':'FAIL','upgrade':'NOT_EXECUTED','successful_transitions':0,'required_transitions':6,'target_serial':'66JP6XEL','target_slot':'/c1/e65/s6','model':'WUH722424ALE604','initial_fw':'LVGAWHA2','alternate_target':'PPGAWD07','final_fw':'LVGAWHA2','methods':[{'method':m,'result':'FAIL','error_code':'18100243','message':'SCSI command failed','evidence':p.relative_to(root).as_posix()} for m,p in zip(methods,paths)],'smart':'PASS','smart_error_counter_unchanged':smart_checks,'smart_error_log_count':0,'sel':'PASS','sel_new_entries':0,'controller_state':'Optimal','final_vds':4,'final_pds':12,'raid1_configuration_recreated':True,'original_raid1_data_integrity':'NOT_VERIFIED','os_log_note':'One Synchronize Cache(10) failed / DID_NO_CONNECT entry occurred while the authorized RAID1 deletion removed the old virtual device. Retained in raw logs; no cause investigation performed.'}
(root/'RESULTS.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
report=['# Single-disk firmware upgrade/downgrade test','','Overall verdict: FAIL. Successful firmware transitions: 0/6.','Downgrade: FAIL. Upgrade: NOT EXECUTED because the alternate firmware was never activated.','','Target: /c1/e65/s6, DID 25, serial 66JP6XEL, WWN 5000CCA2FAE5D4C4, model WUH722424ALE604. Initial/final firmware: LVGAWHA2. Attempted alternate firmware: PPGAWD07.','','The operator confirmed both supplied firmware images are compatible and authorized any necessary dangerous operation on all twelve HDDs. Only the existing RAID1 was released for a single-disk JBOD attempt; RAID0/5/10 were retained.','','| Attempt | Disk state and method | Tool result | Actual FW |','|---|---|---|---|']
for n,m in enumerate(methods,1):report.append(f'| {n} | {m} | FAIL: 18100243 / SCSI command failed | LVGAWHA2 |')
report+=['','Acceptance: three successful upgrades and three successful downgrades, actual version readback, normal OS/disk state, no related OS/BMC SEL/SMART errors. The required firmware change failed; a same-version operation was not counted as a transition. No firmware model/signature check was bypassed.','','SMART: PASS. Complete smartctl text/JSON and ps3cli 512-byte SMART data are retained. Health passed; ATA error-log count and self-test error count are zero. Attributes 5/184/188/196/197/198/199 are unchanged against the initial real capture. Target disk media/other/predictive error counters are zero.','','BMC hardware log/SEL: PASS. Initial and final SEL snapshots are identical, with zero new entries. Old power/fan/boot events preceding this execution are baseline history.','','OS log observation: deleting the old RAID1 device produced one Synchronize Cache(10) failed: hostbyte=DID_NO_CONNECT entry at 14:57:54 +08:00; the corresponding dmesg/messages original lines are retained. No root-cause investigation was performed.','','Restoration: RAID1 was recreated on drives 65:6-7 using the original 64 KB strip, 512-byte sector, full size, WT, nora, pdcache=off and RAID1 name. Final controller Optimal; RAID0/1/5/10 all Optl; four VDs and twelve physical drives present; target disk Online at LVGAWHA2. The RAID1 was deleted and recreated; original data integrity was not validated or claimed restored.','','Evidence: FW降级测试/尝试记录 contains all four rejected attempts; 恢复与SMART contains saved original layout, JBOD preparation, complete SMART and final restored layout/logs. Each test folder contains 脚本. Raw source archives and initial precheck reports remain under 预检查. Firmware images and workbook are preserved.']
(root/'RESULT.md').write_text('\n'.join(report)+'\n',encoding='utf-8')
(root/'SUMMARY.md').write_text('\n'.join(report)+'\n',encoding='utf-8')
for folder in ('FW升级测试','FW降级测试'):
 dest=root/folder
 scripts=dest/'脚本';scripts.mkdir(exist_ok=True)
 for p in (root/'脚本').iterdir():
  if p.is_file():shutil.copy2(p,scripts/p.name)
 shutil.copytree(final,dest/'恢复与SMART')
 shutil.copy2(root/'RESULTS.json',dest/'RESULTS.json')
 if folder=='FW降级测试':
  attempts=dest/'尝试记录';attempts.mkdir()
  for name,source in [('01_online_mode7',root/'预检查'/'attempt_mode7'/'raw'),('02_online_modeE',root/'预检查'/'attempt_modeE'/'raw'),('03_jbod_mode7',root/'预检查'/'attempt_jbod_raw')]:shutil.copytree(source,attempts/name)
  (attempts/'04_jbod_mode7_chunksize1').mkdir()
  shutil.copy2(paths[-1],attempts/'04_jbod_mode7_chunksize1'/paths[-1].name)
  sub=report
 else:sub=['# Single-disk firmware upgrade test','','Verdict: NOT EXECUTED. The required downgrade to PPGAWD07 failed in four documented supported-method attempts; the disk remained at LVGAWHA2. No successful version transition occurred, so three upgrades cannot be claimed.','','See ../RESULT.md and ../FW降级测试/尝试记录 for failures. 恢复与SMART contains the normal final state, complete SMART records and restored RAID1 configuration. Scripts are in 脚本.']
 (dest/'RESULT.md').write_text('\n'.join(sub)+'\n',encoding='utf-8')
 manifest=[]
 for p in sorted(dest.rglob('*')):
  if p.is_file() and p.name!='SHA256SUMS':manifest.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(dest).as_posix())
 (dest/'SHA256SUMS').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
 archive=root/(folder+'_20261013.zip')
 with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED) as z:
  for p in sorted(dest.rglob('*')):
   if p.is_file():z.write(p,Path(folder)/p.relative_to(dest))
 with zipfile.ZipFile(archive) as z:
  assert z.testzip() is None
  for line in manifest:
   digest,name=line.split('  ',1)
   assert hashlib.sha256((dest/name).read_bytes()).hexdigest()==digest
   assert hashlib.sha256(z.read(folder+'/'+name)).hexdigest()==digest
 print(folder+' ZIP_HASH_CONTENT_PASS bytes='+str(archive.stat().st_size))
(root/'SHA256SUMS').write_text('\n'.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name for p in (root/'RESULT.md',root/'RESULTS.json',root/'FW升级测试_20261013.zip',root/'FW降级测试_20261013.zip'))+'\n',encoding='utf-8')
print('FINAL_VERDICT=FAIL; UPGRADE=NOT_EXECUTED; TRANSITIONS=0/6; RESTORED_VD_PD=4/12')