#!/bin/bash
set -u
export LC_ALL=C
S=${1:?slot}
SN=${2:?sn}
base=/root/raid10i_item10_os_20261020/oob_s$S
mkdir -p "$base"
printf 'SLOT=%s CAPTURED_AT=' "$S"; date -Is
ps3cli /c1 /e0 /s$S show all > "$base/state_now.txt"
grep -E "^\s+\|0:$S |SN *=" "$base/state_now.txt" | head -3
ipmitool sel elist > "$base/sel_now.txt"
diff /root/raid10i_item10_os_20261020/final_verify/sel_final.txt "$base/sel_now.txt" | grep "^>" | tail -4
