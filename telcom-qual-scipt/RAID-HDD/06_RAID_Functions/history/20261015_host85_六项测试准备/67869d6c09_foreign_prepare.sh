#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_sixcases_20261015
case_dir=$base/15_foreign
mkdir -p "$case_dir"
exec > >(tee "$case_dir/prepare_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run original_foreignautoimport ps3cli /c1 show foreignautoimport
run original_vd ps3cli /c1 /v0 show all
grep -q CASE15_18_R1 "$case_dir/original_vd.txt"
grep -q 'Active Operations *= *None' "$case_dir/original_vd.txt"
run original_members ps3cli /c1 /e0 /sall show
run disable_boot_autoimport ps3cli /c1 set foreignautoimport=off
run remove_spare_for_pull ps3cli /c1 /e0 /s2 delete hotsparedrive
run locate_slot0 ps3cli /c1 /e0 /s0 start locate
run locate_slot1 ps3cli /c1 /e0 /s1 start locate
run ready_members ps3cli /c1 /e0 /sall show
run ready_vd ps3cli /c1 /v0 show
echo 'READY_PULL_BOTH: enclosure0 slots0,1; SN=PPH9YBXP,PPHA8U6P; wait for removal capture before reinsertion'
