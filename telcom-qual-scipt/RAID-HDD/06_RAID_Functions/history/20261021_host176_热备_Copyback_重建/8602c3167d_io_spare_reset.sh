#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /e65 /s4 show all > os_io/baseline/spare_reset_gate.txt
grep -E 'SN[[:space:]]*=[[:space:]]*69HV9T8F' os_io/baseline/spare_reset_gate.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood' os_io/baseline/spare_reset_gate.txt
echo 'RESOLVED_DISPOSABLE_TARGET: only 65:4 SN69HV9T8F; temporary VD metadata preparation'
ps3cli /c1 add vd r0 size=1GB name=IO_SPARE_PREP drives=65:4 pdcache=off WT force nora
ps3cli /c1 /vall show > os_io/baseline/spare_reset_vds.txt
id=$(python3 - <<'PY'
import re,pathlib
s=pathlib.Path('os_io/baseline/spare_reset_vds.txt').read_text()
m=re.findall(r'\|\d+/(\d+)\s*\|RAID0[^\n]*IO_SPARE_PREP',s)
assert len(m)==1
assert m[0]!='0'
print(m[0])
PY
)
ps3cli /c1 /v"$id" show all > os_io/baseline/spare_reset_tempvd.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|Online' os_io/baseline/spare_reset_tempvd.txt
ps3cli /c1 /v"$id" del
ps3cli /c1 /e65 /s4 show all | tee os_io/baseline/spare_reset_final.txt
grep -E '\|65:4[[:space:]]*\|16[[:space:]]*\|UGood[[:space:]]*\|-' os_io/baseline/spare_reset_final.txt
kill -0 "$(cat os_io/workload/fio.pid)"
date -Is
