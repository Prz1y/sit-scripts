#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/cycle_s4/offline
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '
[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '
'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s
' "${PIPESTATUS[0]}"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_DATA_DISK_MOUNTED; exit 43; fi
ps3cli /c1 /e0 /s2 show all > "$out/ghs_before.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/ghs_before.txt"
ps3cli /c1 /e0 /s4 show all > "$out/target_before.txt"
grep -q 'SN *= *PPHA38WP' "$out/target_before.txt"
grep -Eq '\|0:4 *\|21 *\|Online' "$out/target_before.txt"
ps3cli /c1 /v1 show all > "$out/vd_before.txt"
grep -Eq '\|1/1 *\|RAID0 *\|Optl' "$out/vd_before.txt"
ps3cli /c1 /e0 /sall show rebuild > "$out/rebuild_before.txt"
if grep -q 'In Progress' "$out/rebuild_before.txt"; then echo STOP_REBUILD_ACTIVE; exit 44; fi
run sel_before ipmitool sel elist
run set_offline ps3cli /c1 /e0 /s4 set offline
ps3cli /c1 /e0 /s4 show all > "$out/target_after.txt"
grep -Eq '\|0:4 *\|21 *\|(Offln|Offline)' "$out/target_after.txt"
ps3cli /c1 /v1 show all > "$out/vd_after.txt"
grep -Eaq '\|1/1 *\|RAID0 *\|(Dgrd|Offln|Fail|Offline)' "$out/vd_after.txt"
ps3cli /c1 /e0 /sall show > "$out/pds_after.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/pds_after.txt"
ps3cli /c1 /e0 /sall show rebuild > "$out/rebuild_after.txt"
if grep -q 'In Progress' "$out/rebuild_after.txt"; then echo WARN_REBUILD_ACTIVE; fi
run sel_after ipmitool sel elist
diff -u "$out/sel_before.txt" "$out/sel_after.txt" > "$out/sel_added.txt" || true
printf '
SEL_ADDED:
'; cat "$out/sel_added.txt"
run native_events ps3cli /c1 show events type=latest count=15
echo OFFLINE_EVIDENCE_COMPLETE_SLOT4
