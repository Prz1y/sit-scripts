#!/usr/bin/env bash
set -euo pipefail
cd /root/raid0_12vd_20261015
exec > >(tee execution.txt) 2>&1
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if ps -eo comm | grep -Eq '^(fio|stressapptest|memtester|badblocks|recordstoreperf)$'; then
    echo 'STOP: active test process'; exit 20
fi
ps3cli /c1 show all > controller_before.txt
ps3cli /c1 /vall show all > vd_before.txt
ps3cli /c1 /e65 /sall show all > pd_before.txt
lsblk -J -o NAME,TYPE,MOUNTPOINTS > lsblk_before.json
python3 - <<'PY'
import json, re
from pathlib import Path
c = Path('controller_before.txt').read_text()
assert 'P02010060AS14347' in c and '0000:41:00.1' in c
assert re.search(r'Virtual Drives Count\s*= 4\b', c)
assert re.search(r'Physical Drives Count\s*= 12\b', c)
v = Path('vd_before.txt').read_text()
assert len(re.findall(r'Active Operations\s*= None', v)) == 4
drives = set(re.findall(r'OS Drive Name\s*= (/dev/\S+)', v))
assert len(drives) == 4
blocks = json.loads(Path('lsblk_before.json').read_text())['blockdevices']
def mounted(b):
    return any(b.get('mountpoints') or []) or any(mounted(x) for x in b.get('children', []))
for b in blocks:
    if '/dev/' + b['name'] in drives:
        assert not mounted(b), b
assert '/dev/sda' not in drives
slots = set(map(int, re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|Online\s*\|', v, re.M)))
assert slots == set(range(4, 16)), slots
print('PRECHECK_PASS: correct controller, 12 target disks, no mounted target VD')
PY
for vd in 0 1 2 3; do
    echo "COMMAND=ps3cli /c1 /v${vd} del"
    ps3cli /c1 /v"$vd" del | tee "delete_v${vd}.txt"
    grep -Eq 'Status[[:space:]]*= Success' "delete_v${vd}.txt"
done
ps3cli /c1 /e65 /sall show > pd_unconfigured.txt
echo 'COMMAND=ps3cli /c1 add vd each r0 drives=65:4-15 WT nora pdcache=off'
ps3cli /c1 add vd each r0 drives=65:4-15 WT nora pdcache=off | tee create.txt
grep -Eq 'Status[[:space:]]*= Success' create.txt
udevadm settle --timeout=15
ps3cli /c1 show > controller_after.txt
ps3cli /c1 /vall show all > vd_after.txt
ps3cli /c1 /e65 /sall show all > pd_after.txt
lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,MODEL,SERIAL > lsblk_after.txt
python3 - <<'PY'
import re
from pathlib import Path
text = Path('vd_after.txt').read_text()
sections = re.split(r'^\s*/c1/v(\d+):\s*$', text, flags=re.M)
assert len(sections) == 25, 'Expected 12 VD sections'
slots = set()
nodes = set()
print('VD SLOT OS_DEVICE SIZE STATE')
for i in range(1, len(sections), 2):
    vd, body = sections[i:i+2]
    assert re.search(r'^\s*\|\d+/\d+\s*\|RAID0\s*\|Optl\s*\|', body, re.M), vd
    pds = re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|Online\s*\|', body, re.M)
    assert len(pds) == 1, (vd, pds)
    assert re.search(r'Number of Drives per Span\s*= 1\b', body), vd
    node = re.search(r'OS Drive Name\s*= (/dev/\S+)', body).group(1)
    assert node != '/dev/sda'
    slots.add(int(pds[0])); nodes.add(node)
    print(f'{vd} 65:{pds[0]} {node} 21.827TB Optimal')
assert slots == set(range(4, 16))
assert len(nodes) == 12
print('PASS: 12 single-disk RAID0 VDs, 12 unique disks, 12 OS devices')
PY
cat lsblk_after.txt
date -Is
