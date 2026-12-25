#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 set moveback=off
ps3cli /c1 /e65 /s4 abort moveback
ps3cli /c1 /v0 show all | tee os_io/baseline/v0_after_abort_moveback.txt
ps3cli /c1 /e65 /s4 show all > os_io/baseline/s4_after_abort.txt
ps3cli /c1 /e65 /s6 show all > os_io/baseline/s6_before_reset.txt
ps3cli /c1 show moveback
sed -n '1,23p' os_io/baseline/s4_after_abort.txt
kill -0 "$(cat os_io/workload/fio.pid)"
date -Is
