#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
! pgrep -x fio
! pgrep -x dd
ps3cli /call show > clear_to_ug/controllers_gate.txt
ps3cli /c1 /vall show all > clear_to_ug/volumes_gate.txt
ps3cli /c1 /e65 /sall show all > clear_to_ug/drives_gate.txt
ps3cli /c1 /e65 /sall show > clear_to_ug/pds_gate.txt
python3 - <<'PY'
from pathlib import Path
import re,subprocess,json
c=Path('clear_to_ug/controllers_gate.txt').read_text()
parts=re.split(r'Controller (\d+):',c)
assert set(parts[1::2])=={'0','1'}
for cid,text in zip(parts[1::2],parts[2::2]):
 assert 'P02010060AS14347' in text
 if cid=='0':assert re.search(r'Physical Drives Count\s*=\s*0\b',text) and re.search(r'Virtual Drives Count\s*=\s*0\b',text)
 else:assert '0000:41:00.1' in text and re.search(r'Physical Drives Count\s*=\s*12\b',text)
p=Path('clear_to_ug/pds_gate.txt').read_text()
assert set(map(int,re.findall(r'\|65:(\d+)\s*\|\d+\s*\|',p)))==set(range(4,16))
osdisk=json.loads(subprocess.check_output(['lsblk','-J','-d','-o','NAME,SERIAL','/dev/sda']))['blockdevices'][0]
assert osdisk['serial']=='VDF25020800A002642'
assert '/0000:41:00.' not in str(Path('/sys/class/block/sda/device').resolve())
def check(n):
 assert not n.get('mountpoint'),n
 assert not list((Path('/sys/class/block')/Path(n['name']).name/'holders').glob('*')),n
 for child in n.get('children',[]):check(child)
v=Path('clear_to_ug/volumes_gate.txt').read_text()
for dev in re.findall(r'OS Drive Name\s*=\s*(/dev/\S+)',v):
 assert dev!='/dev/sda'
 for n in json.loads(subprocess.check_output(['lsblk','-J','-p','-o','NAME,MOUNTPOINT',dev]))['blockdevices']:check(n)
for n in json.loads(subprocess.check_output(['lsblk','-J','-p','-o','NAME,MOUNTPOINT','/dev/sdb']))['blockdevices']:check(n)
print('RESOLVED_DELETE_TARGETS: host10.8.149.176 SNQMR805KC0006A /c1 all VDs and 12 test disks65:4-15; bootdrive included; OS /dev/sda SNVDF25020800A002642 EXCLUDED')
PY
ps3cli /c1 /e65 /s13 show rebuild > clear_to_ug/rebuild_before_abort.txt
if grep -Eq '\|In Progress[[:space:]]*\|' clear_to_ug/rebuild_before_abort.txt; then ps3cli /c1 /e65 /s13 abort rebuild; fi
ps3cli /c1 /e65 /sall show rebuild | tee clear_to_ug/rebuild_stopped.txt
ps3cli /c1 /vall show > clear_to_ug/vds_before_delete.txt
ps3cli /c1 /e65 /s15 set bootdrive=off
ids=$(python3 - <<'PY'
from pathlib import Path
import re
s=Path('clear_to_ug/vds_before_delete.txt').read_text()
a=re.findall(r'\|\d+/(\d+)\s*\|RAID',s)
assert set(a)=={'0','3','4','5','7'},a
print(' '.join(a))
PY
)
for id in $ids; do
 echo "DELETE_RESOLVED_VD=/c1/v$id"
 ps3cli /c1 /v"$id" del
done
for slot in {4..15}; do
 echo "SET_RESOLVED_UGOOD=/c1/e65/s$slot"
 ps3cli /c1 /e65 /s"$slot" set good force
done
ps3cli /c1 /e65 /sall show | tee clear_to_ug/pds_after_set.txt
ps3cli /c1 show
ps3cli /c1 set eghs eug=on
ps3cli /c1 set moveback=on
date -Is
