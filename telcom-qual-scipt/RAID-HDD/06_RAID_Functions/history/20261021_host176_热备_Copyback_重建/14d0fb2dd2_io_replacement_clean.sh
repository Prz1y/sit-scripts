#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /e65 /s4 show all | tee os_io/baseline/replacement_before_foreign_clear.txt
ps3cli /c1 /fall show | tee os_io/baseline/foreign_before_clear.txt
grep -E 'SN[[:space:]]*=[[:space:]]*69HV9T8F' os_io/baseline/replacement_before_foreign_clear.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood' os_io/baseline/replacement_before_foreign_clear.txt
if grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood[[:space:]]*\|F' os_io/baseline/replacement_before_foreign_clear.txt; then
 grep -Eq 'Total Foreign Drive Groups[[:space:]]*=[[:space:]]*0' os_io/baseline/foreign_before_clear.txt
 ps3cli /c1 /fall del
fi
ps3cli /c1 /e65 /s4 show all | tee os_io/baseline/replacement_clean.txt
ps3cli /c1 /v0 show > os_io/baseline/v0_ready.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood[[:space:]]*\|-' os_io/baseline/replacement_clean.txt
grep -E '\|0/0[[:space:]]*\|RAID1[[:space:]]*\|Optl' os_io/baseline/v0_ready.txt
kill -0 "$(cat os_io/workload/fio.pid)"
date -Is
