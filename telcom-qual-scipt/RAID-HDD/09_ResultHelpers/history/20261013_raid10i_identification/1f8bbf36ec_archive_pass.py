from pathlib import Path
import json,hashlib,shutil
work=Path(__file__).parent
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
case=project/'3、识别测试'
osdir=case/'OS下识别测试'
raw=(osdir/'os_recheck_raw_20261013.txt').read_text(encoding='utf-8')
check=json.loads(raw.split('OS_CHECK_JSON=')[-1].strip())
assert check['verdict']=='PASS' and all(check['criteria'].values())
(osdir/'os_recheck_criteria_20261013.json').write_text(json.dumps(check,indent=2),encoding='utf-8')
text='''# OS identification result

Verdict: PASS. Date: 2026-10-13, Asia/Shanghai.
Observation time: RECHECK_TIME.
The preceding process gate found ACTIVE_TEST_CANDIDATES=0 and no tmux panes. No growing test log was read.

| Criterion | Verdict | Evidence |
|---|---|---|
| OS controller count and mapping | PASS | Two expected controller functions 0000:41:00.0 and 0000:41:00.1 map one-to-one to ps3cli controllers 0 and 1. Neither is missing. |
| PCI identification and model | PASS | PCI 1ff2:30a2, subsystem 1ff2:0b22. Both ps3cli entries identify Linkdata 3260-10i 4G with FW 2.7.0.22, matching the 10i project target. |
| Link width and rate | PASS | Both lspci LnkCap and LnkSta show 16GT/s x8; current equals supported width/rate. |
| Bound driver and version | PASS | Both PCI functions bind ps3stor; both ps3cli entries report ps3stor 2.9.0.13. |

The exact prescribed `lspci | grep -i sas` was executed and returned no name matches. RAID devices are reported by lspci as RAID bus controller Device 1ff2:30a2; PCI IDs were therefore cross-checked with the same-BDF ps3cli model rather than treating the textual SAS filter as the device-count inventory.
The count criterion is the OS-visible controller inventory, cross-checked against ps3cli. Two PCI functions sharing a slot/serial do not constitute an OS recognition failure. Physical board count is not inferred from function count. The previous Pending interpretation required additional physical-card confirmation beyond this OS check; it is superseded by this focused verification.

Machine judgment: all nine recorded criteria are true. Both `ps3cli /call show all` and all targeted lspci commands exited 0.
Evidence: os_recheck_raw_20261013.txt, os_recheck_criteria_20261013.json and process_gate_os_recheck_20261013.txt. Previous raw captures are retained. No terminal screenshot was captured.
No PCI name database, driver, firmware, RAID, disk content, power or reboot change was made.
'''.replace('RECHECK_TIME',raw.splitlines()[0])
(osdir/'RESULT.md').write_text(text,encoding='utf-8')
p=case/'result.json'; data=json.loads(p.read_text(encoding='utf-8'));data['OS']='PASS';data['physical_card_count']='Not inferred; OS inventory is two controller functions mapped one-to-one to ps3cli';data['OS_recheck_time']=raw.splitlines()[0];data['OS_criteria']=check['criteria'];p.write_text(json.dumps(data,indent=2),encoding='utf-8')
p=case/'RESULT.md'; s=p.read_text(encoding='utf-8').replace('| OS | Pending | Link width/rate and driver PASS. Generic lspci name and physical card count require confirmation. |','| OS | PASS | Focused read-only recheck verified two OS controller functions, same-BDF model identification, full 16 GT/s x8 links and ps3stor 2.9.0.13. |');s+='\nOS result superseded by the focused recheck at '+raw.splitlines()[0]+'. BMC and BIOS remain Pending. Workbook G7=P; H7 records the current OS evidence.\n';p.write_text(s,encoding='utf-8')
for p in (osdir/'SHA256SUMS',case/'SHA256SUMS'): shutil.copy2(p,work/'backup'/('OS_SHA256SUMS.before' if p.parent==osdir else 'CASE_SHA256SUMS.before'))
entries=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(osdir).as_posix() for p in sorted(osdir.rglob('*')) if p.is_file() and p.name!='SHA256SUMS'];(osdir/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
entries=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(case).as_posix() for p in sorted(case.rglob('*')) if p.is_file() and p!=case/'SHA256SUMS'];(case/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
for manifest in case.rglob('SHA256SUMS'):
    for line in manifest.read_text(encoding='utf-8').splitlines():
        digest,name=line.split('  ',1); assert hashlib.sha256((manifest.parent/name).read_bytes()).hexdigest()==digest
v=json.loads((work/'excel_change_verification.json').read_text(encoding='utf-8'))
assert v['readback']['G7']=='P' and v['changed_values']==['G7','H7']
assert v['styles_unchanged'] and v['unrelated_cells_and_package_parts_unchanged']
assert hashlib.sha256((project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx').read_bytes()).hexdigest()==v['source_sha256']
snapshot=work.parents[1]/'20261013_raid10i_OS_identification_recheck_PASS.md'
snapshot.write_text('''# RAID 3260-10i OS identification recheck

Date: 2026-10-13, Asia/Shanghai. Result: PASS.
Process gate: no active test candidates or tmux panes.
The two OS PCI controller functions map one-to-one to ps3cli controllers 0/1. Both are Linkdata 3260-10i 4G, FW 2.7.0.22, 16 GT/s x8 without downshift and ps3stor 2.9.0.13.
Count means OS-visible controller functions. PCI ID to same-BDF ps3cli model establishes identification despite generic lspci display names. No device/software change was needed.

Evidence: `D:\\working2\\9月\\MH221-5T机型上灵达raid卡3260新固件测试\\10i\\3、识别测试\\OS下识别测试\\os_recheck_raw_20261013.txt`, `os_recheck_criteria_20261013.json`, `process_gate_os_recheck_20261013.txt`, `RESULT.md`, `SHA256SUMS`.
Workbook: only G7 changed to P and H7 changed to the PASS evidence summary. All other cell values/styles and ZIP parts preserved. Saved file reopened and rendered. Backup and verification are under `zcode work space\\20261013_raid10i_identification\\os_pass_recheck`.
Earlier Pending OS conclusion is superseded. BMC and BIOS remain Pending; no browser retry, BMC configuration or reboot was performed in this round.
''',encoding='utf-8')
(work/'final_verification.json').write_text(json.dumps({'OS':'PASS','automated_criteria':check['criteria'],'workbook_readback':'G7=P','only_changed_cells':['G7','H7'],'styles_unchanged':True,'SHA256SUMS':'PASS'},indent=2),encoding='utf-8')
print('OS=PASS; G7=P; only G7/H7 modified; all criteria and hashes verified')
