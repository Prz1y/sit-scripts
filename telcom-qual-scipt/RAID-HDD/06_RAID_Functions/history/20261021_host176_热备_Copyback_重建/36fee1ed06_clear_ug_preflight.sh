#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p clear_to_ug/preflight
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
dmidecode -s system-serial-number
ps3cli /call show all > clear_to_ug/preflight/controllers.txt
ps3cli /c1 /vall show all > clear_to_ug/preflight/volumes.txt
ps3cli /c1 /e65 /sall show all > clear_to_ug/preflight/drives.txt
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL,WWN | tee clear_to_ug/preflight/lsblk.txt
findmnt /
ps -eo pid,ppid,comm,args > clear_to_ug/preflight/processes.txt
awk '$3 ~ /^(fio|dd|badblocks|stress|stress-ng)$/ {print}' clear_to_ug/preflight/processes.txt
for path in os_io/workload os_io/extension; do
 if [[ -e "$path/fio.pid" ]]; then echo "TRACKED $path PID=$(cat "$path/fio.pid")"; fi
done
ps3cli /call show
ps3cli /c1 /vall show
ps3cli /c1 /e65 /sall show
ps3cli /c1 /e65 /sall show rebuild
ps3cli /c1 /e65 /sall show moveback
ipmitool sel elist > clear_to_ug/preflight/sel.txt
date -Is
