#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
! pgrep -x fio
ps3cli /c1 /e65 /sall show | tee clear_to_ug/pds_continue_before.txt
python3 - <<'PY' > clear_to_ug/remaining_slots.txt
from pathlib import Path
import re
s=Path('clear_to_ug/pds_continue_before.txt').read_text()
a=re.findall(r'\|65:(\d+)\s*\|\d+\s*\|(\w+)\s*\|',s)
assert len(a)==12
for slot,state in a:
 if state!='UGood':print(slot,state)
PY
while read -r slot state; do
 echo "CONVERT_REMAINING_SLOT=$slot PREVIOUS=$state"
 ps3cli /c1 /e65 /s"$slot" set good force
done < clear_to_ug/remaining_slots.txt
ps3cli /c1 /e65 /sall show | tee clear_to_ug/pds_after_continue.txt
ps3cli /c1 set eghs eug=on
ps3cli /c1 set moveback=on
ps3cli /call show > clear_to_ug/controllers_after.txt
ps3cli /c1 show bootdrive
ps3cli /c1 /fall show
date -Is
