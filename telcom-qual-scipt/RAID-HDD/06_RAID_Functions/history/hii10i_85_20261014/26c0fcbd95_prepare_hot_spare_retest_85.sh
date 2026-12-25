#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_spare_85_20261014_1053
mkdir -p "$base/baseline" "$base/preparation"
exec > >(tee "$base/preparation/terminal_raw.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
run(){ local label=$1;shift;printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n';ps3cli "$@" | tee "$base/preparation/$label.txt";grep -Eq 'Status *= *Success' "$base/preparation/$label.txt"; }
run controller /c1 show all
grep -q 'Product Name *= *3260-10i 4G' "$base/preparation/controller.txt"
grep -q 'PCI Address *= *0000:41:00.1' "$base/preparation/controller.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then echo STOP_MOUNTED_TEST_DISK;exit 4;fi
ps3cli /c1 /vall show all > "$base/baseline/vds.txt"
ps3cli /c1 /e0 /sall show all > "$base/baseline/pds.txt"
ps3cli /c3 /vall show all > "$base/baseline/18i_vds.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
grep -q 'RAID5' "$base/baseline/vds.txt";grep -q 'RAID10' "$base/baseline/vds.txt"
run delete_restored_raid5 /c1 /v0 del force
run delete_restored_raid10 /c1 /v1 del force
run create_rebuild_fixture /c1 add vd r1 drives=0:0-1 size=16GB name=ITEM09_SPARE_R1 pdcache=off WT nora strip=64 SectorSize=512
run prevent_background_init /c1 /v0 set autobgi=off
run fixture_fast_init /c1 /v0 start init
sleep 5
run init_readback /c1 /v0 show init
grep -q 'Not in Progress' "$base/preparation/init_readback.txt"
run configure_hot_spare /c1 /e0 /s2 add hotsparedrive
run hot_spare_readback /c1 /e0 /s2 show all
grep -Eq '\|0:2 *\|[0-9]+ *\|GHS *\|' "$base/preparation/hot_spare_readback.txt"
# Keep non-test free drives assigned to prevent competing automatic replacements.
run reserve_other_disks /c1 add vd r0 drives=0:3-7 size=1GB name=ITEM09_RESERVED pdcache=off WT nora strip=64 SectorSize=512
run set_capture_rebuild_rate /c1 set rebuildrate=5
run locate_pull_target /c1 /e0 /s0 start locate
run ready_vds /c1 /vall show all
run ready_members /c1 /e0 /sall show all
run ready_controller /c1 show all
ipmitool sel elist > "$base/sel_before_pull.txt"
date -Is > "$base/ready_at.txt"
echo READY_PHYSICAL_PULL_CONFIGURED_GHS > "$base/STATUS.txt"
echo 'READY:RAID1_V0=16GB;MEMBERS=0:0-1;HOTSPARE=0:2_GHS;PULL_TARGET=0:0_SERIAL_PPH9YBXP;REBUILD_RATE=5;RESTORE_RATE=30'