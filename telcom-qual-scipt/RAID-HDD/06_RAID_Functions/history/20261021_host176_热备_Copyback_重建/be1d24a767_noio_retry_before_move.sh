#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s10 show all > os_noio_retry/before_move_s10.txt
ps3cli /c1 /v0 show all > os_noio_retry/before_move_v0.txt
ps3cli /c1 /e65 /sall show > os_noio_retry/before_move_pds.txt
ps3cli /c1 show eghs > os_noio_retry/before_move_emergency.txt
python3 - <<'PY'
from pathlib import Path
import re,subprocess
v=Path('os_noio_retry/before_move_v0.txt').read_text();s=Path('os_noio_retry/before_move_s10.txt').read_text();p=Path('os_noio_retry/before_move_pds.txt').read_text();e=Path('os_noio_retry/before_move_emergency.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Dgrd',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'\|65:10\s*\|21\s*\|UGood',s)
assert re.search(r'SN\s*=\s*66JP8LNL',s)
assert not re.search(r'\|65:13\s*\|',p)
assert re.search(r'\|EmergencyUG\s*\|Off',e)
for name in ['fio','dd','badblocks','stress-ng']:assert subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==1,name
print('VERIFIED: replacement65:10 SN66JP8LNL UGood; destination65:13 absent; RAID1 degraded; no IO')
PY
ps3cli /c1 /e65 /s10 abort locate
ps -p "$(cat os_noio_retry/observer.pid)" -o pid,lstart,args
cat os_noio_retry/observe/heartbeat.txt
ipmitool sel elist > os_noio_retry/sel_before_move.txt
ps3cli /c1 show events type=latest count=50 > os_noio_retry/events_before_move.txt
date -Is
echo READY_MOVE_65_10_SN_66JP8LNL_TO_EMPTY_65_13
