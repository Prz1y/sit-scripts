#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/restoration"
mkdir -p "$out"
exec > >(tee "$out/terminal_foreign_recovery.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$out/$label.txt";grep -Eq 'Status *= *Success' "$out/$label.txt"; }
run identity_after_recovery /c1 show all
grep -q 'PCI Address *= *0000:41:00.1' "$out/identity_after_recovery.txt"
ps3cli /c1 /vall show all > "$out/empty_before_restore.txt" || true
grep -q 'Description = VD not found' "$out/empty_before_restore.txt"
run authorized_foreign_before_clear /c1 /fall show all
run clear_authorized_foreign /c1 /fall delete
run pds_after_foreign_clear /c1 /e0 /sall show
run restore_raid5_after_foreign_clear /c1 add vd r5 drives=0:0-3 size=all pdcache=default WB ra strip=256 SectorSize=512
run prevent_unrequested_full_bgi_r5 /c1 /v0 set autobgi=off
run restore_raid10_after_foreign_clear /c1 add vd r10 drives=0:4-7 PdPerArray=2 size=all pdcache=default WB ra strip=256 SectorSize=512
run prevent_unrequested_full_bgi_r10 /c1 /v1 set autobgi=off
run final_vds /c1 /vall show all
run final_pds /c1 /e0 /sall show all
run final_controller /c1 show all
run final_bgi /c1 /vall show bgi
run final_init /c1 /vall show init
run final_cc /c1 /vall show cc
run final_erase /c1 /e0 /sall show erase
run final_patrol /c1 show patrolread
run final_autobgi /c1 /vall show autobgi
ps3cli /c3 /vall show all > "$out/final_18i_vds.txt"
ipmitool sel elist > "$out/final_sel.txt"
lsblk -b -o NAME,TYPE,SIZE,MODEL,SERIAL,MOUNTPOINTS > "$out/final_lsblk.txt"
echo 'RESTORED_LAYOUT_VERIFY_CAPACITIES_AND_MEMBERS;AUTOBGI_OFF_BASELINE_UNKNOWN;OLD_DATA_NOT_RESTORED' > "$out/result.txt"
echo RESTORED_LAYOUT_REBUILD_FAILED > "$base/STATUS.txt"
date -Is > "$out/end.txt"
echo 'RESTORATION_COMMANDS_COMPLETE;REBUILD_RATE=30;LOCATE_OFF;AUTOBGI_OFF_TO_PREVENT_UNREQUESTED_LONG_IO'