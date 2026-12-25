from pathlib import Path
import json,re,shutil,hashlib,zipfile
root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\7、存储控制器管理软件测试')
work=Path(r'D:\working2\9月\zcode work space\management_tools_20261013')
raw=(work/'installation_and_info.txt').read_text(encoding='utf-8')
proof=(work/'compact_proof_and_vd_layout.txt').read_text(encoding='utf-8')
info=raw.split('CONTROLLER_INFORMATION\n',1)[1].split('BLOCK_DEVICES\n',1)[0]
checks={'binary_in_path':'/usr/bin/ps3cli' in raw,'tool_help_and_version':'Storage Management Command Line Tool 2.9.0.13' in raw,'query_exit_zero':'QUERY_EXIT=0' in proof,'two_queries_success':len(re.findall(r'^\s*Status\s*=\s*Success',info,re.M))==2,'expected_model_both_functions':len(re.findall(r'Product Name\s*=\s*3260-10i 4G',info))==2,'serial_matches':len(re.findall(r'Serial Number\s*=\s*P02010060AS14347',info))==2,'firmware_matches':len(re.findall(r'Firmware Version\s*=\s*2.7.0.22',info))==2,'driver_matches':len(re.findall(r'Driver Version\s*=\s*2.9.0.13',info))==2,'both_optimal':len(re.findall(r'Controller Status\s*=\s*Optimal',info))==2,'bdf_mapping_correct':all(x in info for x in ('0000:41:00.0','0000:41:00.1')),'os_pci_ids_match':proof.count('Device [1ff2:30a2]')==2 and proof.count('Subsystem: Device [1ff2:0b22]')==2,'os_driver_binding_match':proof.count('Kernel driver in use: ps3stor')==2,'four_vds_twelve_pds':bool(re.search(r'Virtual Drives Count\s*=\s*4',info)) and bool(re.search(r'Physical Drives Count\s*=\s*12',info))}
assert all(checks.values())
install=root/'存储控制器管理软件安装';infodir=root/'存储控制器信息检查'
compact=proof.split('FULL_VD_PROPERTIES',1)[0]
(install/'installation_proof.txt').write_text(compact,encoding='utf-8')
(install/'criteria.json').write_text(json.dumps({k:v for k,v in checks.items() if k in ('binary_in_path','tool_help_and_version','query_exit_zero','two_queries_success')},indent=2),encoding='utf-8')
(install/'RESULT.md').write_text('''# Management software installation proof

Result: PASS. The operator's existing installation result P is confirmed by current executable/version/query evidence; no repeat installation was performed.
Observed at 2026-10-13 16:42:08 +08:00 on machine QMR805KC0006A.

| Criterion | Actual evidence | Verdict |
|---|---|---|
| Installed executable available | /usr/bin/ps3cli, executable, 4,289,720 bytes | PASS |
| Tool starts and displays version/help | Storage Management Command Line Tool 2.9.0.13; help exit 0 | PASS |
| Installed tool can communicate with target | /call show all exit 0; both functions Status Success | PASS |

Binary SHA-256: 6104ccc1c74dd0f487151769ad38db9a1d13f7a9f61e2ab0b372d885f723d484.
The binary is not RPM-owned; RPM ownership is not an installation acceptance criterion. Current callable installation is proven without asserting a historical installer return code.
Evidence: installation_proof.txt and criteria.json; scripts in 脚本. Original existing screenshot remains preserved in 10i.
''',encoding='utf-8')
(infodir/'controller_information.txt').write_text(info,encoding='utf-8')
(infodir/'os_pci_crosscheck.txt').write_text(proof.split('OS_PCI_CHECK\n')[1].split('FULL_VD_PROPERTIES')[0],encoding='utf-8')
(infodir/'criteria.json').write_text(json.dumps(checks,indent=2),encoding='utf-8')
for p in (install/'脚本').glob('*.sh'):shutil.copy2(p,infodir/'脚本'/p.name)
(infodir/'RESULT.md').write_text('''# Storage controller information check

Result: PASS. Actual software query succeeded and the reported identity/driver/PCI mapping matches the current target.
Observed at 2026-10-13 16:42:08 +08:00 on machine QMR805KC0006A.

| Field | Actual value | Verdict |
|---|---|---|
| Product | Both functions: Linkdata 3260-10i 4G | PASS |
| Serial | P02010060AS14347 | PASS |
| Firmware | 2.7.0.22 | PASS |
| Driver | ps3stor 2.9.0.13 | PASS |
| Controller/PCI mapping | /c0 -> 0000:41:00.0; /c1 -> 0000:41:00.1 | PASS |
| OS PCI IDs and binding | 1ff2:30a2, subsystem 1ff2:0b22; both bound to ps3stor | PASS |
| Controller health | Both Optimal | PASS |
| Arrays/drives on /c1 | 4 VDs and 12 PDs | PASS |

The two software entries are PCI/controller functions; physical board count is not inferred from function count.
Evidence: controller_information.txt, os_pci_crosscheck.txt, criteria.json and 脚本. No firmware, driver or RAID change was performed.
''',encoding='utf-8')
for dest in (install,infodir):
 manifest=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(dest).as_posix() for p in sorted(dest.rglob('*')) if p.is_file() and p.name!='SHA256SUMS']
 (dest/'SHA256SUMS').write_text('\n'.join(manifest)+'\n',encoding='utf-8')
 archive=root/(dest.name+'_20261013.zip')
 with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED) as z:
  for p in sorted(dest.rglob('*')):
   if p.is_file():z.write(p,Path(dest.name)/p.relative_to(dest))
 with zipfile.ZipFile(archive) as z:
  assert z.testzip() is None
  for line in manifest:
   h,name=line.split('  ',1);assert hashlib.sha256(z.read(dest.name+'/'+name)).hexdigest()==h
 print(dest.name+'=PASS ZIP_HASH_CONTENT_PASS')
common=root/'存储控制器管理工具常用命令测试'
(common/'RESULT.md').write_text('''# Common management-command test status

Status: NOT STARTED. Full-case acceptance: PENDING.
The operator confirmed all three item-7 subcases. No array creation/deletion, disk-state mutation, locate, erase or patrol test action has been executed in this round.

Required verification prerequisite is unavailable: the current Chrome control connection returned nodeRepl.fetch request failed; the in-app browser could not open the live BMC URL because of ERR_CERT_AUTHORITY_INVALID. The case explicitly requires BMC web storage information updates and related SEL records after commands, so CLI success or IPMI SEL alone cannot replace the web check.
The operator has been asked to restore a controllable, trusted BMC storage-management page. The computer-use policy requires the operator to handle browser certificate/security warnings.

Planned coverage: RAID0/1/5/10/50 creation/deletion; Online/Offline/UG/JBOD/HS states; physical/VD/JBOD locate; physical/VD/JBOD erase; patrol-read coverage and corresponding BMC web/SEL evidence. Read current EXECUTION_PLAN.md before continuing.
''',encoding='utf-8')
(root/'RESULT.md').write_text('''# Storage controller management software test

| Subcase | Result | Actual completed work |
|---|---|---|
| Management software installation proof | PASS | Current ps3cli executable, version, hash and successful hardware query captured; existing installation retained |
| Controller information check | PASS | Both controller functions, model, serial, firmware, driver, PCI mapping and state checked |
| Common management commands | PENDING / NOT STARTED | Requires a working BMC web evidence path before destructive command testing |

The operator authorized all three subcases. No common-command test mutation has been executed in this round. The BMC web prerequisite is unavailable due to a Chrome bridge connection failure and an in-app certificate error. IPMI SEL will be used for event-log evidence after the required web path is available.
Source workbook results were not edited. Reports, actual raw evidence and scripts are in the corresponding subcase folders. The installation and information-check ZIP files passed CRC and per-entry SHA-256 checks.
''',encoding='utf-8')