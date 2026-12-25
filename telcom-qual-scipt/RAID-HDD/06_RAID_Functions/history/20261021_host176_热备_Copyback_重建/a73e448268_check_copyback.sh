#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
mkdir -p copyback/after_insert
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s4 show all | tee copyback/after_insert/s4.txt
ps3cli /c1 /v0 show all | tee copyback/after_insert/v0.txt
ps3cli /c1 /e65 /sall show | tee copyback/after_insert/pds.txt
ps3cli /c1 /e65 /s4 show rebuild | tee copyback/after_insert/rebuild_s4.txt
ps3cli /c1 /e65 /s13 show rebuild | tee copyback/after_insert/rebuild_s13.txt
ps3cli /c1 /e65 /s4 show help > copyback/after_insert/pd_show_help.txt
ipmitool sel elist > copyback/after_insert/sel.txt
ps3cli /c1 show events type=latest count=100 > copyback/after_insert/events.txt
tail -n 14 copyback/after_insert/sel.txt
grep -Ei 'Event Description.*(copy|rebuild|insert|spare|OPTIMAL|DEGRADED)' copyback/after_insert/events.txt | head -n 35 || true
grep -Ei 'copy|rebuild' copyback/after_insert/pd_show_help.txt || true
date -Is
