#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio_retry/after_pull
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee os_noio_retry/after_pull/v0.txt
ps3cli /c1 /e65 /sall show | tee os_noio_retry/after_pull/pds.txt
ps3cli /c1 show eghs | tee os_noio_retry/after_pull/emergency.txt
ipmitool sel elist > os_noio_retry/after_pull/sel.txt
ps3cli /c1 show events type=latest count=60 > os_noio_retry/after_pull/events.txt
python3 - <<'PY'
from pathlib import Path
import re
v=Path('os_noio_retry/after_pull/v0.txt').read_text();p=Path('os_noio_retry/after_pull/pds.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Dgrd',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert not re.search(r'\|65:13\s*\|',p)
assert not re.search(r'\|65:\d+\s*\|\d+\s*\|(?:GHS|Rebuild)',p)
print('VERIFIED: RAID1 degraded; 65:13 absent, 65:5 Online; no automatic spare takeover')
PY
tail -n 8 os_noio_retry/after_pull/sel.txt
ps -p "$(cat os_noio_retry/observer.pid)" -o pid,lstart,args
date -Is
