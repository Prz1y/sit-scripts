#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_erase_patrol_20261013_1728
mkdir "$base";mkdir "$base/backup" "$base/work"
exec > >(tee "$base/terminal_raw.txt") 2>&1
trap 'rc=$?;printf "%s\n" "$rc" > "$base/launch_exit.txt";date -Is > "$base/launch_end.txt";echo "LAUNCH_EXIT=$rc"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli hdparm stressapptest memtester badblocks;do if pgrep -x "$name" >/dev/null;then exit 3;fi;done
op() {
 local label=$1;shift
 printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n'
 set +e
 ps3cli "$@" 2>&1 | tee "$base/work/$label.txt"
 local rc=${PIPESTATUS[0]}
 set -e
 printf '%s\n' "$rc" > "$base/work/$label.exit"
 [[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$base/work/$label.txt"
}
ps3cli /c1 show all > "$base/backup/controller.txt"
ps3cli /c1 /vall show all > "$base/backup/vds.txt"
ps3cli /c1 /e65 /sall show all > "$base/backup/pds.txt"
ps3cli /c1 /vall show autobgi > "$base/backup/autobgi.txt"
ps3cli /c1 show patrolread > "$base/backup/patrol.txt"
ps3cli /c1 /e65 /sall show patrolread > "$base/backup/patrol_drives.txt"
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/backup/lsblk.txt"
ipmitool sel elist > "$base/backup/sel.txt"
grep -q 'Serial Number *= *P02010060AS14347' "$base/backup/controller.txt"
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then exit 4;fi
for opcheck in bgi init cc;do
 ps3cli /c1 /vall show "$opcheck" > "$base/backup/$opcheck.txt"
 if grep -E '^ *\|[0-9]' "$base/backup/$opcheck.txt" | grep -v 'Not in Progress' | grep -q .;then exit 5;fi
done
date -Is > "$base/start.txt"
op delete_original_r0 /c1 /v0 del force
op delete_original_r1 /c1 /v1 del force
op create_small_r0 /c1 add vd r0 drives=65:4-5 size=1GB name=ERASE_TEST pdcache=off WT nora strip=64 SectorSize=512
op disable_small_autobgi /c1 /v0 set autobgi=off
op set_target_jbod /c1 /e65 /s7 set jbod
ps3cli /c1 /v0 show all > "$base/work/logical_before.txt"
ps3cli /c1 /e65 /s6 show all > "$base/work/physical_before.txt"
ps3cli /c1 /e65 /s7 show all > "$base/work/jbod_before.txt"
grep -Eq '\|65:6 *\|[0-9]+ *\|UGood *\|' "$base/work/physical_before.txt"
grep -Eq '\|65:7 *\|[0-9]+ *\|JBOD *\|' "$base/work/jbod_before.txt"
if op erase_logical_start /c1 /v0 start erase simple;then echo 'LOGICAL_START=SUCCESS' > "$base/logical_launch.txt";else echo 'LOGICAL_START=NOT_SUCCESS' > "$base/logical_launch.txt";fi
sleep 5
op erase_logical_status /c1 /v0 show erase || true
if op erase_physical_start /c1 /e65 /s6 start erase simple;then echo 'PHYSICAL_START=SUCCESS' > "$base/physical_launch.txt";else echo 'PHYSICAL_START=NOT_SUCCESS' > "$base/physical_launch.txt";fi
if op erase_jbod_start /c1 /e65 /s7 start erase simple;then echo 'JBOD_START=SUCCESS' > "$base/jbod_launch.txt";else echo 'JBOD_START=NOT_SUCCESS' > "$base/jbod_launch.txt";fi
sleep 30
op erase_logical_status_after /c1 /v0 show erase || true
op erase_physical_status_after /c1 /e65 /s6 show erase || true
op erase_jbod_status_after /c1 /e65 /s7 show erase || true
op patrol_existing_status /c1 show patrolread || true
op patrol_existing_drives /c1 /e65 /sall show patrolread || true
ipmitool sel elist > "$base/sel_after_launch.txt"
printf '\nLAUNCH_SUMMARY\n';cat "$base"/*_launch.txt
