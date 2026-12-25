#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p raid1_reinsert_check
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee raid1_reinsert_check/v0.txt
ps3cli /c1 /e65 /sall show > raid1_reinsert_check/pds.txt
ps3cli /c1 /e65 /sall show all > raid1_reinsert_check/drives.txt
ps3cli /c1 /e65 /sall show rebuild > raid1_reinsert_check/rebuild.txt
ps3cli /c1 show eghs | tee raid1_reinsert_check/emergency.txt
ipmitool sel elist > raid1_reinsert_check/sel.txt
ps3cli /c1 show events type=latest count=100 > raid1_reinsert_check/events.txt
python3 - <<'PY'
from pathlib import Path
import re
v=Path('raid1_reinsert_check/v0.txt').read_text(); d=Path('raid1_reinsert_check/drives.txt').read_text()
assert '22a5000155f71d1a' in v
slots=re.findall(r'\|65:(\d+)\s*\|\d+\s*\|(Online|Rebuild|Replace)',v)
for slot,state in slots:
 m=re.search(r'Drive /c1/e65/s'+slot+r' - Detailed Information:(.*?)(?=Drive /c1/e65/s\d+ - Detailed Information:|$)',d,re.S)
 sn=re.search(r'SN\s*=\s*(\S+)',m.group(1)).group(1) if m else 'UNKNOWN'
 print('RAID1_MEMBER slot=65:'+slot+' SN='+sn+' state='+state)
print('RAID1_OPTIMAL='+str(bool(re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v))))
print('PRESENT_PD_COUNT='+str(len(re.findall(r'\|65:\d+\s*\|\d+\s*\|',Path('raid1_reinsert_check/pds.txt').read_text()))))
PY
date -Is
