#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/cases/state_offline_online_force_retest"
mkdir -p "$out"
exec > >(tee "$out/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$out/$label.txt";grep -Eq 'Status *= *Success' "$out/$label.txt"; }
ipmitool sel elist > "$out/sel_before.txt"
run before_vd /c1 /v0 show all
grep -q 'ITEM09_R1' "$out/before_vd.txt"
run offline /c1 /e0 /s0 set offline
run offline_readback /c1 /e0 /s0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|Offline *\|' "$out/offline_readback.txt"
run online_force /c1 /e0 /s0 set online force
run online_readback /c1 /e0 /s0 show all
grep -Eq '\|0:0 *\|[0-9]+ *\|Online *\|' "$out/online_readback.txt"
echo PASS_WITH_DOCUMENTED_FORCE_OPTION > "$out/result.txt"
ipmitool sel elist > "$out/sel_after.txt"
# Recreate the disposable fixture after the force-online command test.
run delete_fixture /c1 /v0 del force
run create_fresh_fixture /c1 add vd r1 drives=0:0-1 size=1GB name=ITEM09_REBUILD pdcache=off WT nora strip=64 SectorSize=512
run disable_autobgi /c1 /v0 set autobgi=off
run initialize_fixture /c1 /v0 start init
sleep 5
run fixture_final /c1 /v0 show all
run fixture_init /c1 /v0 show init
grep -q 'Not in Progress' "$out/fixture_init.txt"
run fixture_members /c1 /e0 /sall show all
run rebuild_rate /c1 set rebuildrate=1
run locate_pull_target /c1 /e0 /s0 start locate
ipmitool sel elist > "$base/rebuild_sel_baseline.txt"
echo READY_PHYSICAL_PULL_SLOT0_SERIAL_PPH9YBXP > "$base/STATUS.txt"
echo 'OFFLINE_ONLINE_FORCE=PASS;REBUILD_FIXTURE=READY;SLOT0_LOCATE=ON;REBUILD_RATE=1;RESTORE_RATE=30'