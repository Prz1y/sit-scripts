#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_io/after_pull
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee os_io/after_pull/v0.txt
ps3cli /c1 /e65 /sall show | tee os_io/after_pull/pds.txt
ps3cli /c1 /e65 /s4 show all > os_io/after_pull/replacement.txt
ps3cli /c1 /e65 /sall show rebuild > os_io/after_pull/rebuild.txt
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
cat os_io/workload/fio_stderr.txt
cat /sys/block/sdc/stat > os_io/after_pull/blockstat_a.txt
sleep 3
cat /sys/block/sdc/stat > os_io/after_pull/blockstat_b.txt
python3 - <<'PY'
from pathlib import Path
import re
v=Path('os_io/after_pull/v0.txt').read_text();p=Path('os_io/after_pull/pds.txt').read_text();r=Path('os_io/after_pull/replacement.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Dgrd',v)
assert not re.search(r'\|65:13\s*\|',p)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'\|65:4\s*\|16\s*\|UGood',r)
assert re.search(r'SN\s*=\s*69HV9T8F',r)
a=list(map(int,Path('os_io/after_pull/blockstat_a.txt').read_text().split()));b=list(map(int,Path('os_io/after_pull/blockstat_b.txt').read_text().split()))
assert b[0]>a[0] and b[4]>a[4]
print('VERIFIED: target65:13 absent, RAID1 degraded, 65:5 Online; fio ongoing read_delta='+str(b[0]-a[0])+' write_delta='+str(b[4]-a[4]))
PY
ipmitool sel elist > os_io/after_pull/sel.txt
ps3cli /c1 show events type=latest count=60 > os_io/after_pull/events.txt
ps3cli /c1 /e65 /s4 start locate
tail -n 5 os_io/after_pull/sel.txt
date -Is
echo REPLACEMENT_LOCATE_ON_65_4_SN_69HV9T8F
