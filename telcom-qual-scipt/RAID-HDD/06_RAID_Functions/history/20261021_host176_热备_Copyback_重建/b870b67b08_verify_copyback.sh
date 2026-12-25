#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p copyback/final
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s4 show moveback | tee copyback/final/moveback.txt
ps3cli /c1 /v0 show all | tee copyback/final/v0.txt
ps3cli /c1 /e65 /s4 show all > copyback/final/s4.txt
ps3cli /c1 /e65 /s13 show all > copyback/final/s13.txt
ps3cli /c1 /e65 /sall show > copyback/final/pds.txt
ps3cli /c1 /vall show > copyback/final/vds.txt
ps3cli /c1 show bootdrive
ipmitool sel elist > copyback/final/sel.txt
ps3cli /c1 show events type=latest count=100 > copyback/final/events.txt
python3 - <<'PY'
import pathlib,re
base=pathlib.Path('copyback/final')
v=(base/'v0.txt').read_text();p=(base/'s4.txt').read_text();s=(base/'s13.txt').read_text();events=(base/'events.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:4\s*\|15\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert not re.search(r'\|65:13\s*\|',v)
assert re.search(r'SN\s*=\s*66J94GML',p)
assert re.search(r'\|65:13\s*\|16\s*\|GHS',s)
assert 'Moveback automatically started on PD 15(e65/s4) from PD 16(e65/s13)' in events
assert 'Moveback completed' in events
assert '22a5000155f71d1a' in v
print('PASS: automatic Copyback completed; VD0 Optimal, 65:4 SN=66J94GML and 65:5 Online; 65:13 restored GHS')
PY
tail -n 12 copyback/final/sel.txt
grep -Ei 'Event Description.*(Moveback|REPLACE|GSPARE)' copyback/final/events.txt | head -n 18
date -Is
