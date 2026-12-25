#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
date -Is
ps3cli /c1 /e65 /s4 show
ps3cli /c1 /v0 show
cat os_io/baseline/spare_reset_gate.txt | sed -n '1,25p'
ps -p "$(cat os_io/workload/fio.pid)" -o pid,lstart,args
