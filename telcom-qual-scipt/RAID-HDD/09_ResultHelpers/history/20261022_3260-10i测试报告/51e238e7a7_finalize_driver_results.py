from pathlib import Path
import json,re,shutil,hashlib,zipfile
root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\6、驱动测试\存储控制器驱动卸载加载测试')
work=Path(r'D:\working2\9月\zcode work space\driver_reload_20261013');raw=work/'raw'
review=json.loads((work/'log_review.json').read_text())
assert (raw/'unload_exit.txt').read_text().strip()=='0'
assert (raw/'load_exit.txt').read_text().strip()=='0'
assert not re.search(r'^ps3stor\s',(raw/'unloaded/lsmod.txt').read_text(),re.M)
assert 'Kernel driver in use: ps3stor' not in (raw/'unloaded/pci.txt').read_text()
assert (raw/'loaded/pci.txt').read_text().count('Kernel driver in use: ps3stor')==2
checks=json.loads((raw/'state_criteria.json').read_text());assert all(checks.values())
hashes=(raw/'driver_backup/SHA256SUMS.txt').read_text().splitlines();assert hashes[0].split()[0]==hashes[1].split()[0]
for name in ('ps3stor.ko.xz','ps3stor.ko'):
 assert hashlib.sha256((raw/'driver_backup'/name).read_bytes()).hexdigest()==next(x.split()[0] for x in hashes if x.split()[-1].endswith('/driver_backup/'+name))
errors=review['unload_dmesg']['candidates'];assert len(errors)==4
assert all('Synchronize Cache(10) failed' in x and 'DID_NO_CONNECT' in x for x in errors)
load_matches=review['load_dmesg']['candidates']+review['load_messages']['candidates']
assert all('ioTimeOut:0 cancelTimeOut:420 isotoneTimeOut:10' in x for x in load_matches)
# Lifecycle ret:0/init/probe messages at driver priority 4 are normal status output.
normal_patterns=[r'remove (?:start|end)$',r'ready send unload,',r'finished ret:0!',r'driver init start, version\[',r'probe (?:start\.|end\.)$',r'set bit pos \d+$',r'start to send init cmd!',r'init cmd response successfully',r'ctrl info--',r'scan device (?:begin|end),']
unknown=[x for x in review['kernel_warning_or_higher'] if not any(re.search(p,str(x['message'])) for p in normal_patterns)]
assert not unknown
for phase,name in [('before','卸载前'),('unloaded','卸载后'),('loaded','加载后')]:shutil.copytree(raw/phase,root/name)
shutil.copytree(raw/'driver_backup',root/'驱动备份')
for name in ('unload_output.txt','unload_exit.txt','load_output.txt','load_exit.txt','reload_arguments.txt','state_criteria.json','verified_functions.txt','kernel_test_window.jsonl','system_test_window.jsonl','unload_start.txt','load_start.txt'):
 shutil.copy2(raw/name,root/name)
for name in ('unload_dmesg_new.txt','unload_messages_new.txt','unload_sel_new.txt','load_dmesg_new.txt','load_messages_new.txt','load_sel_new.txt'):shutil.copy2(raw/name,root/name)
result={'overall':'FAIL','unload_function':'PASS','unload_log_criterion':'FAIL','load_function':'PASS','load_log_criterion':'PASS','bmc_sel':'PASS','new_sel_entries':0,'module_version':'2.9.0.13','original_module_path':(raw/'driver_backup/original_path.txt').read_text().strip(),'backup_sha256':hashes[1].split()[0],'uncompressed_backup_sha256':hashes[2].split()[0],'related_unload_fail_events':errors,'load_pattern_matches_excluded_as_configuration':load_matches,'normal_driver_priority4_records_excluded':len(review['kernel_warning_or_higher']),'state_criteria':checks,'recovery_state':'Driver loaded, both PCI functions bound, controller Optimal, 4 VDs and 12 PDs; parameters/configuration unchanged','scope':'One unload/reload cycle using the saved original module. No driver package replacement, compilation, RAID configuration change or firmware action.'}
(root/'RESULTS.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
report='''# Storage controller driver unload and load test

Overall verdict: FAIL. Unload/load functions both PASS; the unload log acceptance criterion fails.

| Case step | Function | OS log acceptance | BMC hardware log and SEL | Step verdict |
|---|---|---|---|---|
| Unload existing ps3stor | PASS: rmmod exit 0; module absent and both PCI functions unbound | FAIL: four related Synchronize Cache(10) failed / DID_NO_CONNECT records | PASS: no new SEL entries | FAIL |
| Load saved original ps3stor | PASS: insmod exit 0; version 2.9.0.13 and both bindings restored | PASS: no unexpected related error/fail/warning event; normal lifecycle/configuration prints excluded | PASS: no new SEL entries | PASS |

Acceptance: controller driver unloads and loads successfully; system logs and BMC hardware logs/SEL contain no related error, fail or warning event. The observed unload fail records do not meet that criterion. No hardware-fault cause is asserted and no root-cause investigation was performed.

## Executed method

Original module: /lib/modules/5.10.0-136.12.0.90.ctl3.x86_64/extra/linkdata/ps3stor/ps3stor.ko.xz.
The exact installed file was backed up and SHA-256 checked. A .ko was decompressed from that saved .xz and used for loading, with the original configurable parameters. The descriptive g_version_verbose metadata was not passed as a setting.

```bash
rmmod ps3stor
insmod /root/ps3stor_reload_20261013_1615/driver_backup/ps3stor.ko [saved parameters]
```

Both command exit codes are 0. The module was absent for the unloaded snapshot; both 0000:41:00.0 and 0000:41:00.1 had no bound driver. After loading, both bind ps3stor 2.9.0.13. Original installation files were retained; no package uninstall/install was required for this saved-module unload/load test.

## Observed failed criterion

Each RAID logical disk /dev/sdb, /dev/sdc, /dev/sdd and /dev/sde generated this message during unload, recorded in both dmesg and messages:

```text
Synchronize Cache(10) failed: Result: hostbyte=DID_NO_CONNECT driverbyte=DRIVER_OK
```

There are four events, duplicated across the two log sources. Exact timestamps and original lines are in unload_dmesg_new.txt and unload_messages_new.txt.

Normal driver remove/probe/init/scan/ret:0 messages are printed at journal priority 4 by this driver; their successful lifecycle content is not treated as a separate warning fault. ioTimeOut/cancelTimeOut/isotoneTimeOut values are configuration prints, not timeout events. These exclusions and all exact failure records are encoded in RESULTS.json; no failure is hidden by a broad keyword whitelist.

## Final state and evidence

Controller Optimal; four VDs and twelve physical disks; both PCI functions bound. VD/PD configuration, driver parameters, boot ID and SEL are unchanged. The independent ATA system disk and system mounts remained available throughout. Test performed one unload/load cycle.

Evidence folders: 卸载前, 卸载后, 加载后; driver files: 驱动备份; execution scripts: 脚本. Root text/JSON files contain command exit codes, preserved parameters, phase log differences and machine judgment. Complete raw OS/IPMI records are retained in the phase folders.

The first log-collection step encountered the host journalctl timestamp-format limitation after the driver was already restored. A separate read-only completion step captured the test window and verified the state. No second unload cycle was performed. Intermediate capture work is outside this delivered test directory.
'''
(root/'RESULT.md').write_text(report,encoding='utf-8')
(root/'脚本'/'README.md').write_text('''# Driver test scripts

precheck_driver_ro.sh: read-only dependencies, active processes, module, mount and array checks.
backup_unload_reload_driver.sh: exact module backup and one rmmod/insmod cycle with restoration guard.
complete_driver_verification.sh: completes timestamp-compatible journal collection and state verification.
collect_driver_results.py: collect and compare actual phase captures.
finalize_driver_results.py: encode case judgments and verify report/archive contents.

The supplied .ko.xz/.ko backups have matching recorded hashes. No driver sources or installed package files were edited. Intermediate timestamps/capture failures are outside the delivery.
''',encoding='utf-8')
manifest=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(root).as_posix() for p in sorted(root.rglob('*')) if p.is_file() and p.name!='SHA256SUMS']
(root/'SHA256SUMS').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
archive=root.parent/'存储控制器驱动卸载加载测试_20261013.zip'
with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED) as z:
 for p in sorted(root.rglob('*')):
  if p.is_file():z.write(p,Path(root.name)/p.relative_to(root))
with zipfile.ZipFile(archive) as z:
 assert z.testzip() is None
 for line in manifest:
  h,n=line.split('  ',1);assert hashlib.sha256(z.read(root.name+'/'+n)).hexdigest()==h
print('FUNCTIONS=PASS/PASS; CASE=FAIL; UNLOAD_LOG_FAIL_EVENTS=4; ZIP_HASH_CONTENT_PASS bytes='+str(archive.stat().st_size))