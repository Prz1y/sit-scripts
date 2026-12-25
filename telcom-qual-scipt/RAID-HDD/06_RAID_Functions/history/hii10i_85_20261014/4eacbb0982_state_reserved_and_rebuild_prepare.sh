#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/cases/state_offline_online_reserved_members"
mkdir -p "$out"
exec > >(tee "$out/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$out/$label.txt";grep -Eq 'Status *= *Success' "$out/$label.txt"; }
ipmitool sel elist > "$out/sel_before.txt"
run before_vd /c1 /v0 show all
grep -q 'ITEM09_R1' "$out/before_vd.txt"
run clear_fixture /c1 /v0 del force
# Reserve the six other authorized disks as RAID0 members so no free replacement
# disk can immediately supersede the physical member being tested.
run reserve_other_members /c1 add vd r0 drives=0:2-7 size=1GB name=ITEM09_RESERVED pdcache=off WT nora strip=64 SectorSize=512
run create_state_fixture /c1 add vd r1 drives=0:0-1 size=1GB name=ITEM09_REBUILD pdcache=off WT nora strip=64 SectorSize=512
run disable_autobgi /c1 /v1 set autobgi=off
run initialize_fixture /c1 /v1 start init
sleep 5
run before_offline /c1 /v1 show all
run offline /c1 /e0 /s0 set offline
run offline_readback /c1 /e0 /s0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|Offline *\|' "$out/offline_readback.txt"
run offline_volume /c1 /v1 show all
run online_force /c1 /e0 /s0 set online force
run online_readback /c1 /e0 /s0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|Online *\|' "$out/online_readback.txt"
run online_volume /c1 /v1 show all
endstatus=PASS_WITH_FORCE_AND_NO_FREE_REPLACEMENT_DISKS
echo "$endstatus" > "$out/result.txt"
ipmitool sel elist > "$out/sel_after.txt"
run fixture_init_readback /c1 /v1 show init
grep -q 'Not in Progress' "$out/fixture_init_readback.txt"
run rebuild_rate /c1 set rebuildrate=1
run locate_pull_target /c1 /e0 /s0 start locate
run final_vds /c1 /vall show all
run final_members /c1 /e0 /sall show all
ipmitool sel elist > "$base/rebuild_sel_baseline.txt"
echo 1 > "$base/rebuild_vd_id.txt"
echo READY_PHYSICAL_PULL_SLOT0_SERIAL_PPH9YBXP > "$base/STATUS.txt"
echo 'OFFLINE_ONLINE_FORCE=PASS;REBUILD_VD=1;SLOT0_LOCATE=ON;REBUILD_RATE=1;RESTORE_RATE=30'