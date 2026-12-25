#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/cycle_s3/offline
exec > >(tee -a "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s\n' "${PIPESTATUS[0]}"; }
ps3cli /c1 /v1 show all > "$out/vd_after.txt"
grep -Eaq '\|1/1 *\|RAID0 *\|Dgrd' "$out/vd_after.txt" || grep -Eaq '\|1/1 *\|RAID0 *\|Offln' "$out/vd_after.txt" || grep -Eaq '\|1/1 *\|RAID0 *\|Fail' "$out/vd_after.txt"
ps3cli /c1 /e0 /sall show > "$out/pds_after.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/pds_after.txt"
ps3cli /c1 /e0 /sall show rebuild > "$out/rebuild_after.txt"
if grep -q 'In Progress' "$out/rebuild_after.txt"; then echo WARN_REBUILD_ACTIVE; fi
run sel_after ipmitool sel elist
diff -u "$out/sel_before.txt" "$out/sel_after.txt" > "$out/sel_added.txt" || true
printf '\nSEL_ADDED:\n'; cat "$out/sel_added.txt"
run native_events ps3cli /c1 show events type=latest count=15
echo OFFLINE_EVIDENCE_COMPLETE_SLOT3
