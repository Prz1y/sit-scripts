from pathlib import Path
import json,hashlib,re,shutil
work=Path(__file__).parent
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
case=project/'3、识别测试'
osdir=case/'OS下识别测试'
raw=(osdir/'os_controller_raw_20261013.txt').read_text(encoding='utf-8')
sections=re.split(r'    Controller [01]:|Controller [01]:',raw)
summary={'date':'2026-10-13','timezone':'Asia/Shanghai','process_gate':'No active test candidates; no tmux panes at 09:49:20 +08:00','OS':'Pending','BMC':'Pending','BIOS':'Pending','physical_card_count':'Pending: two PCI functions have the same slot and serial; previous workbook note says dual cards','PCI_functions':['0000:41:00.0','0000:41:00.1'],'model':'3260-10i 4G','vendor':'Linkdata','firmware':'2.7.0.22','PCIe':'Both current/max 16 GT/s x8','driver':'ps3stor 2.9.0.13','SAS_filter':'No matches; pipeline exit 0 1','controller0_PD_VD':[0,0],'controller1_PD_VD':[12,4],'BMC_blocker':'ERR_CERT_AUTHORITY_INVALID','BIOS_blocker':'No applicable existing screenshot; inventory access blocked through BMC','screenshots':'Not available: browser policy prevented binding/capture; OS terminal screenshot not captured; no BIOS screenshot found'}
(case/'result.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
(osdir/'RESULT.md').write_text('''# OS identification result

Verdict: Pending. Observation: 2026-10-13, 09:49:20 to 09:52 +08:00.
Process gate: ACTIVE_TEST_CANDIDATES=0; no tmux panes. No growing test log was read.

| Criterion | Verdict | Evidence |
|---|---|---|
| PCI identification and model | Pending | `lspci | grep -i sas` has no matches. lspci identifies generic Device 1ff2:30a2. ps3cli identifies Linkdata 3260-10i 4G for both PCI functions. |
| Count matches actual installation | Pending | Two functions 0000:41:00.0/.1 share physical slot 10 and controller serial. Previous workbook H5 says dual cards. A physical installation record is required to resolve the count; two functions do not independently prove two physical cards. |
| Link width and rate | PASS | Both LnkCap and LnkSta are 16 GT/s x8, independently read back from PCI sysfs. No link downshift. |
| Bound driver | PASS | Both functions bind ps3stor; modinfo version 2.9.0.13. |

Controller readback: FW 2.7.0.22, both Optimal; controller0 has 0 PD/0 VD; controller1 has 12 PD/4 VD. These OS readings are reference data for later BMC/BIOS comparison, not substitutes for those interfaces.
`/call show all` exited 0. `/call /eall /sall show all` exited 1 with Failure/Command execute failed sections and detailed drive output. The raw output is retained; no root-cause investigation was performed.

Raw evidence: process_gate_20261013.txt, os_pci_raw_20261013.txt, os_controller_raw_20261013.txt. No native terminal screenshot was captured; raw command output is the evidence. PCI status bits are retained without classifying historical latched flags as new test-window failures.
''',encoding='utf-8')
bmc=case/'BMC下识别测试'
(bmc/'browser_access_raw_20261013.txt').write_text('''Read-only browser observations, 2026-10-13 +08:00.
Browser inventory: Chrome extension inventory returned nodeRepl.fetch request failed; no accessible authenticated BMC tab was available.
In-app browser navigation to the authorized target HTTPS endpoint returned:
Browser reported: net::ERR_CERT_AUTHORITY_INVALID
Subsequent tab binding was blocked by Browser Use URL policy. Error page title: 无法访问此站点. Rendered error code: ERR_CERT_AUTHORITY_INVALID.
No certificate bypass, alternate HTTP/API access, login attempt or credential recording was performed.
Screenshot: unavailable because the browser policy prevented binding the error tab.
''',encoding='utf-8')
history=bmc/'historical_20261010'
history.mkdir(exist_ok=True)
src=project/'27、Redfish字段测试/Model/20261010_151439/raw'
for f in src.glob('*.json'): shutil.copy2(f,history/f.name)
(bmc/'RESULT.md').write_text('''# BMC identification result

Verdict: Pending. Browser certificate validation blocked current inventory access with ERR_CERT_AUTHORITY_INVALID. No authorized login was reached. No BMC settings or power controls were changed.

| Required evidence | Verdict | Missing information |
|---|---|---|
| Controller presence, slot, type, manufacturer, model, BDF, RootPortBDF, rated/current width and speed, FW, BBU | Pending | Current authenticated BMC inventory and correspondence to OS functions. |
| Controller sensors | Pending | Current sensor values, limits and health. |
| Attached drive number, presence, position, model, vendor, SAS address, FW, SN, speed, capacity | Pending | Current per-drive BMC inventory for all 12 OS-reported drives. |

Historical reference only: copied three original 2026-10-10 15:14:39 JSON files from `27、Redfish字段测试/Model/20261010_151439/raw`. They report Linkdata 3260-10i 4G, FW 2.7.0.22, slot 10, capacitance Absent and drive counts 0/12. RAIDStorage1 has Drives=[] despite Drives@odata.count=12, so the saved data cannot supply per-drive fields. These dated records do not establish current BMC PASS/FAIL.

Next evidence: a certificate-trusted, authorized BMC session or operator-captured inventory/sensor/drive evidence. No security-policy workaround is authorized. Browser output is in browser_access_raw_20261013.txt; screenshot capture was blocked.
''',encoding='utf-8')
bios=case/'BIOS下识别测试'
images=[str(f.relative_to(project)) for f in project.rglob('*') if f.is_file() and f.suffix.lower() in ('.png','.jpg','.jpeg')]
(bios/'local_inventory_search_20261013.json').write_text(json.dumps({'scope':'Current 10i project; sibling project image filenames also reviewed without treating 18i evidence as 10i evidence','images':images,'applicable_BIOS_screenshots':[],'live_BIOS_inventory':'Not reachable through certificate-blocked BMC','reboot_performed':False},ensure_ascii=False,indent=2),encoding='utf-8')
(bios/'RESULT.md').write_text('''# BIOS identification result

Verdict: Pending. No applicable existing 10i BIOS/HII screenshot was found. Current inventory access through BMC is blocked by certificate validation. No reboot or BIOS configuration change was performed.

| Required evidence | Verdict | Missing information |
|---|---|---|
| Controller count, model, FW, cache, SN | Pending | BIOS/HII inventory screenshot matching this system and controller. |
| Physical drive count, model, FW, status, capacity | Pending | BIOS/HII physical-drive inventory. |
| Logical drive count, status, RAID levels and member mapping | Pending | BIOS/HII logical-drive inventory and member mapping. |

OS readback (two functions, 0/12 PD and 0/4 VD) is reference only. OS-reported BIOS/HII firmware versions do not prove BIOS-interface recognition. Required evidence may be provided from an existing capture or a separately authorized operator-controlled BIOS session.
No BIOS screenshot was available for this round.
''',encoding='utf-8')
(case/'RESULT.md').write_text('''# Item 3 identification test

Date: 2026-10-13, Asia/Shanghai.
Overall verdict: Pending.

| Subcase | Verdict | Reason |
|---|---|---|
| OS | Pending | Link width/rate and driver PASS. Generic lspci name and physical card count require confirmation. |
| BMC | Pending | Current access blocked by ERR_CERT_AUTHORITY_INVALID; required fields and sensors not available. |
| BIOS | Pending | No applicable existing BIOS inventory screenshot and no current accessible inventory. |

The process gate found no active test candidates and no tmux panes. Only PCI/controller read queries and browser navigation were executed. No device configuration, firmware, RAID, disk content, power or reboot action was performed. No growing test logs were read. All evidence folders contain their own SHA256SUMS.

Raw outputs and results are in OS下识别测试, BMC下识别测试 and BIOS下识别测试. Screenshot gaps are explicitly recorded; no screenshot was generated from terminal text or substituted from another machine.
''',encoding='utf-8')
for folder in (osdir,bmc,bios):
    entries=[]
    for p in sorted(folder.rglob('*')):
        if p.is_file() and p.name!='SHA256SUMS': entries.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(folder).as_posix())
    (folder/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
entries=[hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(case).as_posix() for p in sorted(case.rglob('*')) if p.is_file() and p!=case/'SHA256SUMS']
(case/'SHA256SUMS').write_text('\n'.join(entries)+'\n',encoding='utf-8')
print('Evidence archive and SHA256SUMS written; OS/BMC/BIOS=Pending')
