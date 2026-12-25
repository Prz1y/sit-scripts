#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
mkdir -p os_noio_retry/observe
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /v0 show all > os_noio_retry/before_pull_v0.txt
ps3cli /c1 /e65 /s13 show all > os_noio_retry/before_pull_target.txt
ps3cli /c1 /e65 /sall show > os_noio_retry/before_pull_pds.txt
ps3cli /c1 show eghs | tee os_noio_retry/before_pull_emergency.txt
python3 - <<'PY'
from pathlib import Path
import re,subprocess
v=Path('os_noio_retry/before_pull_v0.txt').read_text();t=Path('os_noio_retry/before_pull_target.txt').read_text();p=Path('os_noio_retry/before_pull_pds.txt').read_text();e=Path('os_noio_retry/before_pull_emergency.txt').read_text()
assert re.search(r'\|0/0\s*\|RAID1\s*\|Optl',v)
assert re.search(r'\|65:13\s*\|16\s*\|Online',v)
assert re.search(r'\|65:5\s*\|24\s*\|Online',v)
assert re.search(r'SN\s*=\s*69HV9T8F',t)
assert re.search(r'\|EmergencyUG\s*\|Off',e)
assert not re.search(r'\|65:\d+\s*\|\d+\s*\|GHS',p)
for name in ['fio','dd','badblocks','stress-ng']:assert subprocess.run(['pgrep','-x',name],stdout=subprocess.DEVNULL).returncode==1,name
print('VERIFIED: RAID1 Optimal; target65:13 SN69HV9T8F Online; paired65:5 Online; EmergencyUG Off, no GHS and no IO')
PY
ps3cli /c1 /e65 /s13 abort locate
if [[ -e os_noio_retry/observer.pid ]] && kill -0 "$(cat os_noio_retry/observer.pid)" 2>/dev/null; then echo OBSERVER_ALREADY_RUNNING; else
 nohup bash "$base/observe_noio_retry.sh" > os_noio_retry/observer_terminal.txt 2>&1 < /dev/null &
 echo "$!" > os_noio_retry/observer.pid
fi
sleep 1
ps -p "$(cat os_noio_retry/observer.pid)" -o pid,ppid,lstart,args
cat os_noio_retry/observe/observer_start.txt
date -Is
echo READY_PULL_65_13_SN_69HV9T8F
