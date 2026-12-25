#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
case_dir=/root/raid10i_sixcases_20261015/15_foreign
exec > >(tee "$case_dir/good_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s0 show all > "$case_dir/slot0_before_good.txt"
ps3cli /c1 /e0 /s1 show all > "$case_dir/slot1_before_good.txt"
grep -q 'SN *= *PPH9YBXP' "$case_dir/slot0_before_good.txt"
grep -q 'SN *= *PPHA8U6P' "$case_dir/slot1_before_good.txt"
grep -Eq '\|0:0 +\|23 +\|UBad' "$case_dir/slot0_before_good.txt"
grep -Eq '\|0:1 +\|24 +\|UBad' "$case_dir/slot1_before_good.txt"
run slot0_set_good ps3cli /c1 /e0 /s0 set good
run slot1_set_good ps3cli /c1 /e0 /s1 set good
run foreign_after_good ps3cli /c1 /fall show all
run preview_after_good ps3cli /c1 /fall import preview
