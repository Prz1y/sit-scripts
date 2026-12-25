#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s13 show all > os_io/locate_target.txt
ps3cli /c1 /v0 show all > os_io/locate_v0.txt
grep -E 'SN[[:space:]]*=[[:space:]]*66JP8LNL' os_io/locate_target.txt
grep -E '\|65:13[[:space:]]*\|21[[:space:]]*\|Online' os_io/locate_v0.txt
ps3cli /c1 /e65 /s13 start locate
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
date -Is
