#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p ghs/final
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee ghs/final/v0.txt
ps3cli /c1 /e65 /s13 show rebuild | tee ghs/final/rebuild.txt
ps3cli /c1 /e65 /sall show > ghs/final/pds.txt
ipmitool sel elist > ghs/final/sel.txt
ps3cli /c1 show events type=latest count=100 > ghs/final/events.txt
python3 - <<'PY'
import pathlib,re
v=pathlib.Path('ghs/final/v0.txt').read_text();p=pathlib.Path('ghs/final/pds.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v), 'REBUILD_NOT_COMPLETE'
assert re.search(r'\|65:13\s*\|16\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert not re.search(r'\|65:4\s*\|',p)
assert '22a5000155f71d1a' in v
print('PASS: GHS automatic takeover and rebuild; VD0 Optimal, members 65:13+65:5; 65:4 remains absent')
PY
tail -n 8 ghs/final/sel.txt
grep -Ei 'Event Description.*(Rebuild|DEGRADED|OPTIMAL|removed|spare)' ghs/final/events.txt | head -n 15
date -Is
