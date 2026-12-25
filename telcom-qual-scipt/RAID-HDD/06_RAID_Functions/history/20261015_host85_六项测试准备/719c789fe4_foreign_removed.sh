#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
case_dir=/root/raid10i_sixcases_20261015/15_foreign
exec > >(tee "$case_dir/removed_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run both_removed_pds ps3cli /c1 /e0 /sall show
if grep -Eq '\|0:[01] +\|' "$case_dir/both_removed_pds.txt"; then echo STOP_TARGET_DRIVE_STILL_PRESENT; exit 44; fi
run both_removed_vds ps3cli /c1 /vall show all
run removal_events ps3cli /c1 show events type=latest count=20
echo BOTH_TARGET_DRIVES_CONFIRMED_ABSENT
