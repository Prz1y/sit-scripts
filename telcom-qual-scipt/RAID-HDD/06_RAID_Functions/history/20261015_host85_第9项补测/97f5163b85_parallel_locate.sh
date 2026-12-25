#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_gap_20261015
case_dir=$base/parallel_locate
mkdir -p "$case_dir"
exec > >(tee "$case_dir/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$case_dir/jbod_before.txt"
grep -q 'SN *= *PPHA391P' "$case_dir/jbod_before.txt"
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/jbod_before.txt"
run baseline_sel ipmitool sel elist
run physical_start ps3cli /c1 /e0 /s3 start locate
run logical_start ps3cli /c1 /v0 start locate
run jbod_start ps3cli /c1 /e0 /s2 start locate
run simultaneous_pds ps3cli /c1 /e0 /sall show all
run logical_member_mapping ps3cli /c1 /v0 show all
sleep 10
run simultaneous_sel ipmitool sel elist
run physical_stop ps3cli /c1 /e0 /s3 abort locate
run logical_stop ps3cli /c1 /v0 abort locate
run jbod_stop ps3cli /c1 /e0 /s2 abort locate
run locate_events ps3cli /c1 show events type=latest count=15
run final_sel ipmitool sel elist
echo THREE_LOCATE_COMMANDS_CAPTURED
