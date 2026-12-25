#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p copyback/progress
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
cat copyback/after_insert/pd_show_help.txt
ps3cli /c1 /e65 /sall show | tee copyback/progress/pds.txt
ps3cli /c1 /v0 show all | tee copyback/progress/v0.txt
ps3cli /c1 /e65 /s4 show all > copyback/progress/s4.txt
ps3cli /c1 /e65 /s13 show all > copyback/progress/s13.txt
ps3cli /c1 show events type=latest count=120 > copyback/progress/events.txt
ipmitool sel elist > copyback/progress/sel.txt
grep -Ei 'Event Description.*(copy|replace|rebuild|OPTIMAL|DEGRADED)' copyback/progress/events.txt | head -n 35
tail -n 12 copyback/progress/sel.txt
date -Is
