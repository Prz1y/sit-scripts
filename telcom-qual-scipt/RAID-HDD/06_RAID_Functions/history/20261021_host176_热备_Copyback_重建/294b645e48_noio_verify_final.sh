#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio_retry/final
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all | tee os_noio_retry/final/v0.txt
ps3cli /c1 /e65 /s13 show rebuild | tee os_noio_retry/final/rebuild.txt
ps3cli /c1 /e65 /s13 show all > os_noio_retry/final/s13.txt
ipmitool sel elist > os_noio_retry/final/sel.txt
ps3cli /c1 show events type=latest count=100 > os_noio_retry/final/events.txt
python3 - <<'PY'
from pathlib import Path
import re
b=Path('os_noio_retry/final');v=(b/'v0.txt').read_text();p=(b/'s13.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:13\s*\|21\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'SN\s*=\s*66JP8LNL',p)
assert '22a5000155f71d1a' in v
print('PASS: RAID1 rebuild completed; 65:13 SN66JP8LNL + 65:5 Online, VD0 Optimal')
PY
grep -E '^(Time|Event Description)' os_noio_retry/final/events.txt | sed -n '1,36p'
tail -n 5 os_noio_retry/final/sel.txt
date -Is
