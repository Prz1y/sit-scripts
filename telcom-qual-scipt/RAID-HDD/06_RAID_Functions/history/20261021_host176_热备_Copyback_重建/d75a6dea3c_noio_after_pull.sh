#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio/after_pull
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee os_noio/after_pull/v0.txt
ps3cli /c1 /e65 /sall show | tee os_noio/after_pull/pds.txt
ps3cli /c1 /e65 /s13 show all > os_noio/after_pull/replacement_s13.txt
ipmitool sel elist > os_noio/after_pull/sel.txt
ps3cli /c1 show events type=latest count=70 > os_noio/after_pull/events.txt
python3 - <<'PY'
from pathlib import Path
import re
v=Path('os_noio/after_pull/v0.txt').read_text();p=Path('os_noio/after_pull/pds.txt').read_text();s=Path('os_noio/after_pull/replacement_s13.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Dgrd',v)
assert not re.search(r'\|65:4\s*\|',p)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'\|65:13\s*\|16\s*\|UGood',s)
assert re.search(r'SN\s*=\s*69HV9T8F',s)
assert not re.search(r'\|[^\n]*\|GHS',p)
print('VERIFIED: 65:4 absent, RAID1 degraded; remaining 65:5 Online; replacement 65:13 SN=69HV9T8F UGood; no GHS')
PY
tail -n 10 os_noio/after_pull/sel.txt
ps -p "$(cat os_noio/observer.pid)" -o pid,ppid,lstart,args
cat os_noio/observe/heartbeat.txt
ps3cli /c1 /e65 /s13 start locate
date -Is
echo REPLACEMENT_LOCATE_ON_65_13_SN_69HV9T8F
