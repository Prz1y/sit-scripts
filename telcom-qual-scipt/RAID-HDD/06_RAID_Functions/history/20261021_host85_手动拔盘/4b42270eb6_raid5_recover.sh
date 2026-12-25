#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
exec > >(tee "$base/recover_terminal.txt") 2>&1
set -x
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s3 show all | tee "$base/reinserted.txt"
grep -F PPH9YENP "$base/reinserted.txt"
ps3cli /c1 /v1 show all | grep -F 225d000155366a59
for s in 4 5 6 7; do
 ps3cli /c1 /e0 /s$s show | tee "$base/partner_$s.txt"
 grep -E '\|0:'"$s"'[[:space:]]*\|[0-9]+[[:space:]]*\|Online' "$base/partner_$s.txt"
done
if grep -E '\|0:3[[:space:]]*\|[0-9]+[[:space:]]*\|UBad' "$base/reinserted.txt"; then
 ps3cli /c1 /e0 /s3 set good
fi
ps3cli /c1 /e0 /s3 show | tee "$base/reinserted_state.txt"
if grep -E '\|0:3[[:space:]]*\|[0-9]+[[:space:]]*\|UGood' "$base/reinserted_state.txt"; then
 ps3cli /c1 /e0 /s3 insert dg=1 array=0 row=0
fi
ps3cli /c1 /e0 /s3 show | tee "$base/member_state.txt"
if grep -E '\|0:3[[:space:]]*\|[0-9]+[[:space:]]*\|Offline' "$base/member_state.txt"; then
 ps3cli /c1 /e0 /s3 start rebuild
fi
ps3cli /c1 /e0 /s3 show rebuild
ps3cli /c1 /v1 show
ps3cli /c1 show events type=latest count=40 > "$base/events_after_insert.txt"
ipmitool sel elist > "$base/sel_after_insert.txt"
date -Is
