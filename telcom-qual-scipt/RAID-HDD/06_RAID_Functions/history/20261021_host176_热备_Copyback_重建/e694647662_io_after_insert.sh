#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_io/after_insert
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s13 show all | tee os_io/after_insert/target.txt
ps3cli /c1 /v0 show all | tee os_io/after_insert/v0.txt
ps3cli /c1 /e65 /s13 show rebuild | tee os_io/after_insert/rebuild.txt
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
cat os_io/workload/fio_stderr.txt
cat /sys/block/sdc/stat > os_io/after_insert/blockstat_a.txt
sleep 3
cat /sys/block/sdc/stat > os_io/after_insert/blockstat_b.txt
python3 - <<'PY'
from pathlib import Path
import re
s=Path('os_io/after_insert/target.txt').read_text()
assert re.search(r'SN\s*=\s*69HV9T8F',s)
a=list(map(int,Path('os_io/after_insert/blockstat_a.txt').read_text().split()));b=list(map(int,Path('os_io/after_insert/blockstat_b.txt').read_text().split()))
assert b[0]>a[0] and b[4]>a[4]
print('IO_CONTINUITY_CONFIRMED: read_delta='+str(b[0]-a[0])+' write_delta='+str(b[4]-a[4]))
PY
ipmitool sel elist > os_io/after_insert/sel.txt
ps3cli /c1 show events type=latest count=70 > os_io/after_insert/events.txt
tail -n 8 os_io/after_insert/sel.txt
grep -E '^Event Description.*(Rebuild|inserted|DEGRADED|OPTIMAL)' os_io/after_insert/events.txt | sed -n '1,12p'
date -Is
