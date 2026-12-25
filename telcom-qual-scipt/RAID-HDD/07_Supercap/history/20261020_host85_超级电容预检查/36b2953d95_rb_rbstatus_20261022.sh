#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
ps3cli /c1 /e65 /s4 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:'
ps3cli /c1 /e65 /s4 show rebuild 2>&1 | grep -E '^\|/c1'
ps3cli /c1 /vall show all 2>/dev/null | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo "FIO_PROCS=$(pgrep -cx fio || echo 0)"
dmesg > "$base/dmesg_tmp_st.txt"
diff "$base/dmesg_before_pull.txt" "$base/dmesg_tmp_st.txt" | grep '^>' | tail -6
ipmitool sel elist 2>&1 | tail -3
date -Is
