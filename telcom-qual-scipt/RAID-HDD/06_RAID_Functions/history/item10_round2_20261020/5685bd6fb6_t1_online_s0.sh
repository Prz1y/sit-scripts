#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/cycle_s0/online
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '
[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '
'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s
' "${PIPESTATUS[0]}"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]'; then echo STOP_DATA_DISK_MOUNTED; exit 43; fi
ps3cli /c1 /e0 /s0 show all > "$out/target_before.txt"
grep -q 'SN *= *PPH9YBXP' "$out/target_before.txt"
grep -Eq '\|0:0 *\|23 *\|(Offln|Offline)' "$out/target_before.txt"
run sel_before ipmitool sel elist
run set_online ps3cli /c1 /e0 /s0 set online force
optl=0
for i in $(seq 1 48); do
  ps3cli /c1 /v0 show all > "$out/vd_poll.txt"
  if grep -Eq '\|0/0 *\|RAID1 *\|Optl' "$out/vd_poll.txt"; then optl=1; break; fi
  sleep 5
done
cp "$out/vd_poll.txt" "$out/vd_after.txt"
[ "$optl" = 1 ] || { echo VD_NOT_OPTIMAL_AFTER_ONLINE; exit 45; }
printf 'VD_OPTIMAL_POLLS=%s
' "$i"
ps3cli /c1 /e0 /s0 show all > "$out/target_after.txt"
grep -Eq '\|0:0 *\|23 *\|Online' "$out/target_after.txt"
ps3cli /c1 /e0 /sall show > "$out/pds_after.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/pds_after.txt"
ps3cli /c1 /e0 /sall show rebuild > "$out/rebuild_after.txt"
if grep -q 'In Progress' "$out/rebuild_after.txt"; then echo WARN_REBUILD_STILL_ACTIVE; ps3cli /c1 /e0 /sall show rebuild; fi
run sel_after ipmitool sel elist
diff -u "$out/sel_before.txt" "$out/sel_after.txt" > "$out/sel_added.txt" || true
printf '
SEL_ADDED:
'; cat "$out/sel_added.txt"
run native_events ps3cli /c1 show events type=latest count=15
echo ONLINE_EVIDENCE_COMPLETE_SLOT0
