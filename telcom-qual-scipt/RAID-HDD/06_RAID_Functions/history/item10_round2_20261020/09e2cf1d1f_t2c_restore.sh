#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/s2_restore
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; "$@" 2>&1 | tee "$out/$label.txt"; printf 'EXIT_CODE=%s\n' "${PIPESTATUS[0]}"; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$out/target_before_restore.txt"
grep -q 'SN *= *PPHA391P' "$out/target_before_restore.txt"
if ! grep -Eq '\|0:2 *\|22 *\|GHS' "$out/target_before_restore.txt"; then
  run restore_good ps3cli /c1 /e0 /s2 set good force
  run restore_hotspare ps3cli /c1 /e0 /s2 add hotsparedrive
fi
ps3cli /c1 /e0 /s2 show all > "$out/target_after_restore.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/target_after_restore.txt"
run vds_final ps3cli /c1 /vall show
run pds_final ps3cli /c1 /e0 /sall show
grep -Eq '\|0/0 *\|RAID1 *\|Optl' "$out/vds_final.txt"
grep -Eaq '\|1/1 *\|RAID0 *\|Optl' "$out/vds_final.txt"
echo S2_RESTORED_GHS
