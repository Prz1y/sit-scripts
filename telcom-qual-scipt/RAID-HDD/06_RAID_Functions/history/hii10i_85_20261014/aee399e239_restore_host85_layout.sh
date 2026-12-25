#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/restoration"
mkdir -p "$out"
exec > >(tee "$out/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$out/$label.txt";grep -Eq 'Status *= *Success' "$out/$label.txt"; }
run controller_identity /c1 show all
grep -q 'PCI Address *= *0000:41:00.1' "$out/controller_identity.txt"
run before_vds /c1 /vall show all
grep -q 'ITEM09_RESERVED' "$out/before_vds.txt";grep -q 'ITEM09_REBUILD' "$out/before_vds.txt"
# Stop only the read-only monitor for this completed failed test.
if tmux has-session -t item09_rebuild_85 2>/dev/null;then tmux send-keys -t item09_rebuild_85 C-c;sleep 1;fi
if tmux has-session -t item09_rebuild_85 2>/dev/null;then echo STOP_MONITOR_STILL_RUNNING;exit 8;fi
failure="$base/cases/rebuild_physical_pull"
echo 'FAIL_AUTOMATIC_REBUILD:physical pull/reinsert confirmed; reinserted target UBad; VD Dgrd; native rebuild Not in Progress; Auto Rebuild On' > "$failure/result.txt"
echo FAILED_AUTOMATIC_REBUILD_EVIDENCE_PRESERVED > "$failure/STATUS.txt"
date -Is > "$failure/end.txt"
run stop_locate /c1 /e0 /s0 abort locate
run delete_rebuild_fixture /c1 /v1 del force
run delete_reserved_fixture /c1 /v0 del force
run target_state_before_recovery /c1 /e0 /s0 show all
grep -q 'SN *= *PPH9YBXP' "$out/target_state_before_recovery.txt"
run target_good_recovery /c1 /e0 /s0 set good force
run target_state_after_recovery /c1 /e0 /s0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|UGood *\|' "$out/target_state_after_recovery.txt"
run restore_rebuild_rate /c1 set rebuildrate=30
run restore_raid5 /c1 add vd r5 drives=0:0-3 size=all pdcache=default WB ra strip=256 SectorSize=512
run prevent_unrequested_full_bgi_r5 /c1 /v0 set autobgi=off
run restore_raid10 /c1 add vd r10 drives=0:4-7 PdPerArray=2 size=all pdcache=default WB ra strip=256 SectorSize=512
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