#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item09_prereq_20261020
case_dir=$base/offline_online
mkdir -p "$case_dir"
exec > >(tee "$case_dir/offline_terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$case_dir/$label.txt"; local rc=${PIPESTATUS[0]}; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if ps -eo comm= | awk '/^(fio|badblocks|memtester|stressapptest|ps3cli)$/ {found=1} END{exit !found}'; then exit 42; fi
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then exit 43; fi
run pr_stopped ps3cli /c1 show patrolread
grep -Eq 'PR Current State *\|Stopped' "$case_dir/pr_stopped.txt"
run original_vd ps3cli /c1 /v0 show all
grep -q CASE15_18_R1 "$case_dir/original_vd.txt"
grep -q 'SCSI NAA ID *= *2250000155e26db5' "$case_dir/original_vd.txt"
grep -q 'Active Operations *= *None' "$case_dir/original_vd.txt"
run before_pds ps3cli /c1 /e0 /sall show
if grep -Eq '\|GHS +\|' "$case_dir/before_pds.txt"; then echo STOP_SPARE_WOULD_REPLACE_MEMBER; exit 44; fi
ps3cli /c1 /e0 /s0 show all > "$case_dir/target_identity.txt"
grep -q 'SN *= *PPH9YBXP' "$case_dir/target_identity.txt"
run sel_before ipmitool sel elist
run offline ps3cli /c1 /e0 /s0 set offline
run offline_pds ps3cli /c1 /e0 /sall show
run degraded_vd ps3cli /c1 /v0 show all
grep -Eq '\|0/0 +\|RAID1 +\|Dgrd' "$case_dir/degraded_vd.txt"
run sel_after_offline ipmitool sel elist
echo OFFLINE_STATE_READY_FOR_BMC_CAPTURE
