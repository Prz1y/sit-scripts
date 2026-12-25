from pathlib import Path
import tarfile,hashlib,json,re,shutil,zipfile,difflib
root=Path(__file__).parent.parent
ref=root/'预检查'/'refresh_document_reference'
source=Path(r'C:/Users/Prz1y/Desktop/关于C0230JQ V0233FM V0233FK硬盘FW随线刷新到PPGAWD07的指令说明.docx')
shutil.copy2(source,ref/source.name)
(ref/'source.json').write_text(json.dumps({'original_path':str(source),'sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'document_scope':['WUH722016CLE604','WUH722020CLE604'],'document_transition':'PPGAWD0A -> PPGAWD07','current_model':'WUH722424ALE604','current_fw':'LVGAWHA2','document_hdparm_version':'9.54','observed_hdparm_version':'9.65','authority':'Technical reference only. Operations were authorized by the user, not by this document.'},indent=2),encoding='utf-8')
def extract(p,out):
 out.mkdir()
 with tarfile.open(p) as t:
  for m in t.getmembers():
   relative=Path(m.name)
   assert not relative.is_absolute() and '..' not in relative.parts
   if m.isfile():
    dest=out/relative;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(t.extractfile(m).read())
extract(root/'预检查'/'hdparm_document_evidence.tar.gz',root/'预检查'/'hdparm_document_raw')
extract(root/'预检查'/'document_preparation_restoration.tar.gz',root/'预检查'/'document_restoration_raw')
attempt=root/'预检查'/'hdparm_document_raw'/'downgrade01';final=root/'预检查'/'document_restoration_raw'
assert 'xfer_mode=3 min=8 max=8 size=4096' in (attempt/'download.txt').read_text()
assert 'FAILED: Input/output error' in (attempt/'download.txt').read_text()
assert (attempt/'download_exit.txt').read_text().strip()!='0'
smart=json.loads((attempt/'smartctl_after.json').read_text());assert smart['firmware_version']=='LVGAWHA2';assert smart['smart_status']['passed'];assert smart['ata_smart_error_log']['extended']['count']==0
controller=(final/'controller_restored.txt').read_text();assert re.search(r'Controller Status\s*=\s*Optimal',controller);assert re.search(r'Virtual Drives Count\s*=\s*4',controller);assert re.search(r'Physical Drives Count\s*=\s*12',controller)
assert len(re.findall(r'^\s*\|\d+/\d+\s*\|RAID\d+\s*\|Optl',controller,re.M))==4
base=root/'预检查'/'attempt_mode7'/'raw'/'downgrade01'
assert (base/'sel_before.txt').read_bytes()==(final/'sel_final.txt').read_bytes()
for name in ('dmesg','messages','sel'):
 before=(base/(name+'_before.txt')).read_text(errors='replace').splitlines();after=(final/(name+'_final.txt')).read_text(errors='replace').splitlines()
 new=[x[2:] for x in difflib.ndiff(before,after) if x.startswith('+ ')]
 (final/(name+'_new_all_test_window.txt')).write_text('\n'.join(new)+'\n',encoding='utf-8')
 if name=='dmesg':print('KERNEL_ERROR_LINES='+repr([x for x in new if re.search(r'error|failed|warn|timeout|abort',x,re.I)]))
backup=root/'预检查'/'backup_before_document_retest';backup.mkdir()
for name in ('RESULT.md','SUMMARY.md','RESULTS.json','SHA256SUMS','FW升级测试_20261013.zip','FW降级测试_20261013.zip'):
 shutil.copy2(root/name,backup/name)
result=json.loads((root/'RESULTS.json').read_text())
result['methods'].append({'method':'Document hdparm SATA transfer mode=3 through single JBOD SAT device, hdparm 9.65','result':'FAIL','message':'FAILED: Input/output error','evidence':'预检查/hdparm_document_raw/downgrade01/download.txt'})
result['document_reference']={'scope':'16TB WUH722016CLE604 and 20TB WUH722020CLE604','transition':'PPGAWD0A -> PPGAWD07','current_scope_difference':'24TB WUH722424ALE604 / LVGAWHA2 is not listed in this reference','hdparm_document_version':'9.54','hdparm_actual_version':'9.65','conclusion':'Document-method attempt failed on this current environment; firmware compatibility or original ps3cli failure cause has not been established.'}
result['original_raid1_size_restored_gib']=22351
result['final_fw']='LVGAWHA2';result['document_retest_smart_error_log_count']=0;result['sel_new_entries']=0
(root/'RESULTS.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
append='''

## Refresh-document reference and method retest

Reference: 关于C0230JQ V0233FM V0233FK硬盘FW随线刷新到PPGAWD07的指令说明.docx. The document lists WUH722016CLE604/WUH722020CLE604 and PPGAWD0A -> PPGAWD07. It does not list the current WUH722424ALE604/LVGAWHA2 disk. Its example screenshots contain other models/firmware names and are method illustrations, not compatibility evidence for the current disk.

The document's Arcconf help screenshot distinguishes SATA mode 3 from SAS mode 7. These tool-specific modes are not assumed equivalent to ps3cli modes. The direct method uses hdparm --fwdownload. After the user's existing explicit authorization, the single target was again exposed as JBOD, identified by serial 66JP6XEL, and the documented hdparm command was executed through SAT passthrough.

Document tool version: hdparm 9.54. Actual installed tool: hdparm 9.65. This is a recorded environment difference; the reference was not replicated on its exact hardware/software configuration.

Actual command output:

```text
fwdownload: xfer_mode=3 min=8 max=8 size=4096
FAILED: Input/output error
```

The download returned nonzero. Actual firmware remained LVGAWHA2; successful transitions remain 0/6. The attempted alternate/downgrade is FAIL; upgrade transitions were not executed. SMART health passed and ATA error-log count remained zero. Original/final IPMI SEL text is unchanged.

After this attempt, RAID1 was recreated with size=22351GB to match the original pre-test 22351 GiB capacity, drives 65:6-7, 64 KB strip, 512-byte sector, WT, nora and pdcache=off. Final controller Optimal; RAID0/1/5/10 all Optl; 4 VDs, 12 physical drives, target Online at LVGAWHA2. The VD was deleted/recreated; original data integrity was not verified.

The reference method also failed in the current environment. No cause or firmware incompatibility conclusion is claimed. Current-model manufacturer guidance and a documented supported firmware pair remain the evidence needed to select a further method.

Reference extraction, source hash, screenshots, raw retest output, complete SMART and final restored state are retained under 预检查 and 文档复测. Earlier reports and packages are backed up under 预检查/backup_before_document_retest.
'''
for name in ('RESULT.md','SUMMARY.md'):
 p=root/name;p.write_text(p.read_text(encoding='utf-8')+append,encoding='utf-8')
for folder in ('FW升级测试','FW降级测试'):
 dest=root/folder;new=dest/'文档复测';new.mkdir()
 shutil.copytree(attempt,new/'hdparm_attempt')
 shutil.copytree(final,new/'restoration')
 shutil.copytree(ref,new/'reference')
 shutil.copy2(root/'RESULTS.json',dest/'RESULTS.json')
 p=dest/'RESULT.md';p.write_text(p.read_text(encoding='utf-8')+append,encoding='utf-8')
 for src in (root/'脚本').iterdir():
  if src.is_file():shutil.copy2(src,dest/'脚本'/src.name)
 manifest=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(dest).as_posix() for p in sorted(dest.rglob('*')) if p.is_file() and p.name!='SHA256SUMS']
 (dest/'SHA256SUMS').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
 archive=root/(folder+'_20261013.zip')
 # Old archives were copied to backup above; stage the previous active file before replacement.
 shutil.move(str(archive),str(backup/(folder+'_active_before_repack.zip')))
 with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED) as z:
  for p in sorted(dest.rglob('*')):
   if p.is_file():z.write(p,Path(folder)/p.relative_to(dest))
 with zipfile.ZipFile(archive) as z:
  assert z.testzip() is None
  for line in manifest:
   h,name=line.split('  ',1);assert hashlib.sha256(z.read(folder+'/'+name)).hexdigest()==h
 print(folder+' DOCUMENT_RETEST_PACKAGE_VERIFIED bytes='+str(archive.stat().st_size))
(root/'SHA256SUMS').write_text('\n'.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name for p in (root/'RESULT.md',root/'RESULTS.json',root/'FW升级测试_20261013.zip',root/'FW降级测试_20261013.zip'))+'\n',encoding='utf-8')
print('DOCUMENT_METHOD=FAIL; FINAL_FW=LVGAWHA2; ARRAY_STATE=4_OPTIMAL_VDS_12_PDS')