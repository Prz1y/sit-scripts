#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p os_noio_retry/after_insert_extra_pull
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /sall show | tee os_noio_retry/after_insert_extra_pull/pds.txt
ps3cli /c1 /vall show | tee os_noio_retry/after_insert_extra_pull/vds.txt
ps3cli /c1 /v0 show all | tee os_noio_retry/after_insert_extra_pull/v0.txt
ps3cli /c1 /e65 /sall show rebuild | tee os_noio_retry/after_insert_extra_pull/rebuild.txt
ps3cli /c1 /e65 /sall show all > os_noio_retry/after_insert_extra_pull/drives.txt
ps3cli /c1 show preservedcache
ps3cli /c1 show bootdrive
lsblk -o NAME,TYPE,SIZE,HCTL,MOUNTPOINT,MODEL,SERIAL
findmnt /
ipmitool sel elist > os_noio_retry/after_insert_extra_pull/sel.txt
ps3cli /c1 show events type=latest count=130 > os_noio_retry/after_insert_extra_pull/events.txt
tail -n 24 os_noio_retry/after_insert_extra_pull/sel.txt
grep -E '^(Time|Event Description)' os_noio_retry/after_insert_extra_pull/events.txt | sed -n '1,94p'
ps -p "$(cat os_noio_retry/observer.pid)" -o pid,lstart,args
date -Is
