#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio_retry/baseline
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 show eghs | tee os_noio_retry/baseline/emergency_before.txt
ps3cli /c1 set eghs help | tee os_noio_retry/baseline/emergency_help.txt
ps3cli /c1 /v0 show all | tee os_noio_retry/baseline/v0.txt
ps3cli /c1 /e65 /s13 show all > os_noio_retry/baseline/target13.txt
python3 - <<'PY'
from pathlib import Path
import re
v=Path('os_noio_retry/baseline/v0.txt').read_text();s=Path('os_noio_retry/baseline/target13.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:13\s*\|16\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'SN\s*=\s*69HV9T8F',s)
print('RESOLVED_RETRY_TARGET: current member 65:13 SN=69HV9T8F; paired member 65:5 remains Online')
PY
ps3cli /c1 set eghs eug=off
ps3cli /c1 show eghs | tee os_noio_retry/baseline/emergency_after.txt
ipmitool sel elist > os_noio_retry/baseline/sel.txt
ps3cli /c1 show events type=latest count=60 > os_noio_retry/baseline/events.txt
ps3cli /c1 /e65 /s13 start locate
touch os_noio/observe/stop_requested
date -Is
