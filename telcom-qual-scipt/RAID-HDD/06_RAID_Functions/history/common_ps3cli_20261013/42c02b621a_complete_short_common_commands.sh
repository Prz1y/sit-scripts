#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_short_commands_20261013_1710
mkdir "$base";mkdir "$base/work" "$base/success" "$base/backup"
exec > >(tee "$base/terminal_raw.txt") 2>&1
restore_needed=0
run_cmd() {
 local key=$1;shift
 printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n'
 local rc
 set +e
 ps3cli "$@" 2>&1 | tee "$base/work/$key.txt"
 rc=${PIPESTATUS[0]}
 set -e
 printf '%s\n' "$rc" > "$base/work/$key.exit"
 [[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$base/work/$key.txt"
}
query() {
 local file=$1;shift
 local attempt
 for attempt in 1 2 3;do
  if ps3cli "$@" > "$file.attempt$attempt" 2>&1;then cp "$file.attempt$attempt" "$file";cat "$file";return 0;fi
  sleep 2
 done
 return 1
}
vd_exists() { ps3cli /c1 /vall show all > "$base/work/vd_inventory.txt";grep -q "/c1/v$1:" "$base/work/vd_inventory.txt"; }
restore() {
 local rc=0
 echo 'RESTORE_ORIGINAL_LAYOUT_BEGIN'
 # VD3/RAID10 remains untouched throughout this test.
 for id in 0 1 2;do
  if vd_exists "$id";then run_cmd "restore_delete_$id" /c1 /v"$id" del force || return 1;fi
 done
 for slot in 6 7;do
  query "$base/work/restore_disk_$slot.txt" /c1 /e65 /s"$slot" show all || return 1
  if grep -Eq "\|65:$slot *\|[0-9]+ *\|(GHS|DHS) *\|" "$base/work/restore_disk_$slot.txt";then run_cmd "restore_remove_hs_$slot" /c1 /e65 /s"$slot" delete hotsparedrive || return 1;fi
  if grep -Eq "\|65:$slot *\|[0-9]+ *\|JBOD *\|" "$base/work/restore_disk_$slot.txt";then run_cmd "restore_good_$slot" /c1 /e65 /s"$slot" set good force || return 1;fi
 done
 run_cmd restore_r0 /c1 add vd r0 drives=65:4-5 size=44702GB name=RAID0 pdcache=off WT nora strip=64 SectorSize=512 || return 1
 run_cmd restore_r1 /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512 || return 1
 run_cmd restore_r5 /c1 add vd r5 drives=65:8-11 size=67053GB name=RAID5 pdcache=off WT nora strip=64 SectorSize=512 || return 1
 run_cmd restore_policy0 /c1 /v0 set autobgi=on || return 1
 run_cmd restore_policy1 /c1 /v1 set autobgi=off || return 1
 run_cmd restore_policy2 /c1 /v2 set autobgi=on || return 1
 query "$base/restored_controller.txt" /c1 show all || return 1
 query "$base/restored_vds.txt" /c1 /vall show all || return 1
 query "$base/restored_autobgi.txt" /c1 /vall show autobgi || return 1
 for op in bgi init cc;do ps3cli /c1 /vall show "$op" > "$base/restored_$op.txt";done
 ipmitool sel elist > "$base/sel_final.txt"
 lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/lsblk_final.txt"
 echo 'RESTORE_ORIGINAL_LAYOUT_END'
}
finish() {
 local rc=$?
 trap - EXIT
 if [[ $restore_needed == 1 ]];then
  set +e;restore;restore_rc=$?;set -e
  printf '%s\n' "$restore_rc" > "$base/restore_exit.txt"
  if [[ $restore_rc != 0 ]];then rc=90;echo 'RESTORATION_REQUIRES_ATTENTION';fi
 fi
 printf '%s\n' "$rc" > "$base/script_exit.txt"
 date -Is > "$base/end.txt"
 echo "SCRIPT_EXIT_CODE=$rc"
 exit "$rc"
}
trap finish EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
for name in fio ps3cli hdparm stressapptest memtester badblocks;do if pgrep -x "$name" >/dev/null;then echo "STOP: active $name";exit 3;fi;done
query "$base/backup/controller.txt" /c1 show all
grep -q 'Serial Number *= *P02010060AS14347' "$base/backup/controller.txt"
query "$base/backup/vds.txt" /c1 /vall show all
query "$base/backup/pds.txt" /c1 /e65 /sall show all
query "$base/backup/autobgi.txt" /c1 /vall show autobgi
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS > "$base/backup/lsblk.txt"
findmnt -rn -o SOURCE,TARGET > "$base/backup/mounts.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then echo 'STOP: mounted data disk';exit 4;fi
[[ $(udevadm info --query=path --name=/dev/sda) == */ata* ]]
for op in bgi init cc;do
 ps3cli /c1 /vall show "$op" > "$base/backup/$op.txt"
 if grep -E '^ *\|[0-9]' "$base/backup/$op.txt" | grep -v 'Not in Progress' | grep -q .;then echo 'STOP: active operation';exit 5;fi
done
ipmitool sel elist > "$base/backup/sel.txt"
date -Is > "$base/start.txt"
restore_needed=1
for id in 0 1 2;do run_cmd "prepare_delete_$id" /c1 /v"$id" del force;done
case_begin() { current=$1;mkdir "$base/work/$current";date -Is > "$base/work/$current/start.txt";ipmitool sel elist > "$base/work/$current/sel_before.txt"; }
case_success() {
 date -Is > "$base/work/$current/end.txt";ipmitool sel elist > "$base/work/$current/sel_after.txt"
 echo 'OS_COMMANDS=PASS;BMC_WEB=OPERATOR_VERIFICATION' > "$base/work/$current/result.txt"
 cp -a "$base/work/$current" "$base/success/$current"
 echo "CASE_PASS=$current"
}
create_fixture() {
 local level=$1 drives=$2
 if [[ $level == 50 ]];then run_cmd "${current}_create" /c1 add vd r50 drives="$drives" PdPerArray=3 size=1GB name=CMD_R50 pdcache=off WT nora strip=64 SectorSize=512 || return 1
 elif [[ $level == 10 ]];then run_cmd "${current}_create" /c1 add vd r10 drives="$drives" PdPerArray=2 size=1GB name=CMD_R10 pdcache=off WT nora strip=64 SectorSize=512 || return 1
 else run_cmd "${current}_create" /c1 add vd r"$level" drives="$drives" size=1GB name="CMD_R$level" pdcache=off WT nora strip=64 SectorSize=512 || return 1;fi
 cp "$base/work/${current}_create.txt" "$base/work/$current/create_output.txt"
 cp "$base/work/${current}_create.exit" "$base/work/$current/create_exit.txt"
 query "$base/work/$current/create_readback.txt" /c1 /v0 show all || return 1
 grep -Eq "\|0/0 *\|RAID$level *\|Optl *\|" "$base/work/$current/create_readback.txt" || return 1
 run_cmd "${current}_disable_autobgi" /c1 /v0 set autobgi=off || return 1
}
delete_fixture() {
 run_cmd "${current}_delete" /c1 /v0 del force || return 1
 cp "$base/work/${current}_delete.txt" "$base/work/$current/delete_output.txt"
 cp "$base/work/${current}_delete.exit" "$base/work/$current/delete_exit.txt"
 query "$base/work/$current/delete_readback.txt" /c1 /vall show all || return 1
 ! grep -q '/c1/v0:' "$base/work/$current/delete_readback.txt"
}
for spec in '10 65:4-7';do
 read -r level drives <<< "$spec"
 case_begin "raid${level}_create_delete"
 if create_fixture "$level" "$drives" && delete_fixture;then case_success
 else
  echo "CASE_NOT_PASS=$current"
  if vd_exists 0;then run_cmd "${current}_cleanup" /c1 /v0 del force || exit 10;fi
 fi
done
case_begin disk_online_offline
create_fixture 1 65:4-5
if run_cmd state_offline /c1 /e65 /s4 set offline;then
 cp "$base/work/state_offline.txt" "$base/work/$current/offline_output.txt"
 query "$base/work/$current/offline_readback.txt" /c1 /e65 /s4 show all
 if grep -Eq '\|65:4 *\|[0-9]+ *\|Offln *\|' "$base/work/$current/offline_readback.txt";then offline_ok=1;else offline_ok=0;fi
else offline_ok=0;fi
if run_cmd state_online /c1 /e65 /s4 set online force;then
 cp "$base/work/state_online.txt" "$base/work/$current/online_output.txt"
 sleep 3
 query "$base/work/$current/online_readback.txt" /c1 /e65 /s4 show all
 if grep -Eq '\|65:4 *\|[0-9]+ *\|Online *\|' "$base/work/$current/online_readback.txt";then online_ok=1;else online_ok=0;fi
else online_ok=0;fi
if [[ $offline_ok == 1 && $online_ok == 1 ]];then case_success;else echo 'STATE_PAIR_NOT_VERIFIED';fi
delete_fixture
case_begin locate_fixture_preparation
create_fixture 1 65:4-5
case_begin locate_physical
run_cmd locate_pd_start /c1 /e65 /s4 start locate
sleep 2
run_cmd locate_pd_stop /c1 /e65 /s4 abort locate
cp "$base/work/locate_pd_start.txt" "$base/work/$current/start_output.txt";cp "$base/work/locate_pd_stop.txt" "$base/work/$current/stop_output.txt"
query "$base/work/$current/disk_context.txt" /c1 /e65 /s4 show all
case_success
case_begin locate_logical
run_cmd locate_vd_start /c1 /v0 start locate
sleep 2
run_cmd locate_vd_stop /c1 /v0 abort locate
cp "$base/work/locate_vd_start.txt" "$base/work/$current/start_output.txt";cp "$base/work/locate_vd_stop.txt" "$base/work/$current/stop_output.txt"
query "$base/work/$current/vd_context.txt" /c1 /v0 show all
case_success
delete_fixture
case_begin disk_ug_jbod
run_cmd state_jbod /c1 /e65 /s7 set jbod
cp "$base/work/state_jbod.txt" "$base/work/$current/jbod_output.txt"
query "$base/work/$current/jbod_readback.txt" /c1 /e65 /s7 show all
grep -Eq '\|65:7 *\|[0-9]+ *\|JBOD *\|' "$base/work/$current/jbod_readback.txt"
case_success
case_begin locate_jbod
run_cmd locate_jbod_start /c1 /e65 /s7 start locate
sleep 2
run_cmd locate_jbod_stop /c1 /e65 /s7 abort locate
cp "$base/work/locate_jbod_start.txt" "$base/work/$current/start_output.txt";cp "$base/work/locate_jbod_stop.txt" "$base/work/$current/stop_output.txt"
query "$base/work/$current/jbod_context.txt" /c1 /e65 /s7 show all
case_success
case_begin disk_set_ug
run_cmd state_good /c1 /e65 /s7 set good force
cp "$base/work/state_good.txt" "$base/work/$current/good_output.txt"
query "$base/work/$current/good_readback.txt" /c1 /e65 /s7 show all
grep -Eq '\|65:7 *\|[0-9]+ *\|UGood *\|' "$base/work/$current/good_readback.txt"
case_success
case_begin disk_hotspare
run_cmd state_hs /c1 /e65 /s6 add hotsparedrive
cp "$base/work/state_hs.txt" "$base/work/$current/hs_output.txt"
query "$base/work/$current/hs_readback.txt" /c1 /e65 /s6 show all
grep -Eq '\|65:6 *\|[0-9]+ *\|GHS *\|' "$base/work/$current/hs_readback.txt"
run_cmd state_hs_remove /c1 /e65 /s6 delete hotsparedrive
cp "$base/work/state_hs_remove.txt" "$base/work/$current/hs_remove_output.txt"
query "$base/work/$current/ug_readback.txt" /c1 /e65 /s6 show all
grep -Eq '\|65:6 *\|[0-9]+ *\|UGood *\|' "$base/work/$current/ug_readback.txt"
case_success
echo 'SHORT_COMMAND_SEQUENCE_COMPLETE'
