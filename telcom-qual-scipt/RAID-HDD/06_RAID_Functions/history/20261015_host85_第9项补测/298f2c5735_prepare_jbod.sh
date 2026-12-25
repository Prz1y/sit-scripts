#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_gap_20261015
mkdir -p "$base/baseline" "$base/jbod"
case_dir=$base/jbod
exec > >(tee "$case_dir/prepare_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if ps -eo comm= | awk '/^(fio|badblocks|memtester|stressapptest)$/ {found=1} END{exit !found}'; then echo STOP_ACTIVE_TEST; exit 42; fi
ps3cli /c1 /e0 /s2 show all > "$base/baseline/slot2.txt"
grep -q 'SN *= *PPHA391P' "$base/baseline/slot2.txt"
grep -Eq '\|0:2 +\|22 +\|GHS' "$base/baseline/slot2.txt"
ps3cli /c1 show all > "$base/baseline/controller.txt"
ps3cli /c1 /vall show all > "$base/baseline/vds.txt"
ps3cli /c3 /vall show all > "$base/baseline/excluded_18i.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
ps3cli /c1 show events type=latest count=15 > "$base/baseline/events.txt"
run remove_hotspare ps3cli /c1 /e0 /s2 delete hotsparedrive
run set_jbod ps3cli /c1 /e0 /s2 set jbod
run ready_jbod ps3cli /c1 /e0 /s2 show all
grep -Eq '\|0:2 +\|22 +\|JBOD' "$case_dir/ready_jbod.txt"
run ready_vds ps3cli /c1 /vall show
run sel_after_jbod ipmitool sel elist
echo JBOD_READY_SLOT2_SERIAL_PPHA391P
