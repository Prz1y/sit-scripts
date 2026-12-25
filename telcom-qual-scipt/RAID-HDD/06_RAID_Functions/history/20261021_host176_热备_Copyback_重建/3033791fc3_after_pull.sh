#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p ghs/after_pull
exec > >(tee ghs/after_pull/check.txt) 2>&1
date -Is
ps3cli /c1 /v0 show all | tee ghs/after_pull/v0.txt
ps3cli /c1 /e65 /sall show | tee ghs/after_pull/pds.txt
ps3cli /c1 /e65 /s13 show rebuild | tee ghs/after_pull/rebuild.txt
ps3cli /c1 /e65 /s13 show all > ghs/after_pull/s13.txt
ipmitool sel elist > ghs/after_pull/sel.txt
ps3cli /c1 show events type=latest count=100 > ghs/after_pull/events.txt
ps -p "$(cat ghs/observer.pid)" -o pid,ppid,lstart,args || true
cat ghs/observe/heartbeat.txt
tail -n 110 ghs/observe/transitions.txt
cat ghs/after_pull/sel.txt | tail -n 22
grep -Ei -A 5 -B 3 'rebuild|degrad|missing|removed|spare|copyback' ghs/after_pull/events.txt | tail -n 100 || true
date -Is
