#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio/unexpected_autorebuild
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s13 show all > os_noio/unexpected_autorebuild/s13.txt
ps3cli /c1 /v0 show all > os_noio/unexpected_autorebuild/v0.txt
ps3cli /c1 show events type=latest count=150 > os_noio/unexpected_autorebuild/events.txt
ipmitool sel elist > os_noio/unexpected_autorebuild/sel.txt
ps3cli /c1 /e65 /s13 show rebuild
ps3cli /c1 /e65 /s4 show rebuild || true
grep -E '^Time|^Sequence|^Event Description' os_noio/unexpected_autorebuild/events.txt | head -n 115
tail -n 20 os_noio/unexpected_autorebuild/sel.txt
tail -n 120 os_noio/observe/transitions.txt
ps -p "$(cat os_noio/observer.pid)" -o pid,ppid,lstart,args
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|stress-ng)$/ {print}'
date -Is
