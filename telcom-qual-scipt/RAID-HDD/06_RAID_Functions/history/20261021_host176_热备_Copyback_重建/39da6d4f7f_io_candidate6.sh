#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s4 show moveback | tee os_io/baseline/automatic_moveback_status.txt
ps3cli /c1 /v0 show all > os_io/baseline/v0_after_returned_disk.txt
ps3cli /c1 /e65 /s6 show all > os_io/baseline/replacement_s6_gate.txt
grep -E 'SN[[:space:]]*=[[:space:]]*66JP6XEL' os_io/baseline/replacement_s6_gate.txt
grep -E '\|65:6[[:space:]]*\|25[[:space:]]*\|UBad[[:space:]]*\|-' os_io/baseline/replacement_s6_gate.txt
ps3cli /c1 /e65 /s6 set good
ps3cli /c1 /e65 /s6 show all > os_io/baseline/replacement_s6_ready.txt
sed -n '1,23p' os_io/baseline/replacement_s6_ready.txt
ps3cli /c1 show events type=latest count=40 > os_io/baseline/events_auto_moveback.txt
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
date -Is
