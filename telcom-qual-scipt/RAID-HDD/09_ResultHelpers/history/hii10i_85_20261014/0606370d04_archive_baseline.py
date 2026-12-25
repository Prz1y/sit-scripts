import hashlib,json,re,shutil
from pathlib import Path
work=Path(r'D:\working2\9月\zcode work space\hii10i_85_20261014')
case=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\9、存储控制器功能测试')
out=case/'预检查'/'20261014_101643_host85'
out.mkdir(parents=True,exist_ok=False)
for name in ['precheck_ro.sh','precheck_stdout.txt','baseline_ro.sh','baseline_stdout.txt']:
 shutil.copy2(work/name,out/name)
raw=(work/'baseline_stdout.txt').read_text(encoding='utf-8')
slots=[]
for slot in range(8):
 part=raw.split(f'Drive /c1/e0/s{slot} - Detailed Information:',1)[1]
 sn=re.search(r'^\s*SN\s*=\s*(\S+)',part,re.M).group(1)
 slots.append({'controller':1,'enclosure':0,'slot':slot,'serial':sn})
(out/'disk_map.json').write_text(json.dumps(slots,indent=2),encoding='utf-8')
plan='''# Host85 3260-10i HII functional test

Authorization: operator explicitly approved clearing the eight /c1 member disks and the existing RAID5/RAID10 data on 2026-10-14.
Target: system serial 202511261, /c1, PCI 0000:41:00.1, 3260-10i 4G, firmware/HII 2.7.0.22.
Baseline: VD2 RAID5 slots 0-3; VD3 RAID10 slots 4-7. Both 256KB strip, 512B logical sectors. Raw configuration, physical serial/slot mapping and SEL baseline retained beside this file.

Execution: operator reboots through BMC KVM and enters BIOS Setup/HII. Verify identity and information first. Then create/change/delete RAID0/1/5/10/50 using authorized /c1 disks. Use a temporary redundant volume for member removal/reinsertion and record degraded/rebuilding/optimal transitions, physical states and SEL. Exercise online/offline/UG/JBOD/HS, physical/logical/JBOD locate, erase and patrol functions exposed by HII. Verify BMC storage updates and actual SEL entries for the case. Record unavailable operations without substituting OS commands for HII proof.

Criteria: follow the supplied case table. Creation/deletion/parameter changes require successful HII operation and state readback. Rebuild requires actual completion plus VD/PD updates and SEL evidence. Locate requires actual indicator verification. Erase/patrol criteria for this HII item remain the supplied case criteria; do not inherit revised OS command-only criteria without operator direction.

Recovery: recreate baseline RAID5 on slots 0-3 and RAID10 on slots 4-7 with baseline parameters. Confirm expected capacities/member assignments and Optimal status. Recreated metadata does not restore erased data or original volume identifiers.

Status: precheck and baseline capture completed; BIOS/HII execution awaits operator entering the interface. No reboot, array modification or disk write executed by the assistant.
'''
(out/'PLAN.md').write_text(plan,encoding='utf-8')
manifest={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir() if p.is_file()}
(out/'sha256.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print('BASELINE_ARCHIVED; DISK_SERIAL_MAP=8; SHA256_MANIFEST_SAVED; HII_EXECUTION=NOT_STARTED')