#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
mkdir -p "$base/cases" "$base/baseline"
exec > >(tee "$base/terminal_raw.txt") 2>&1
current=baseline
case_begin(){ current=$1;mkdir -p "$base/cases/$current";date -Is > "$base/cases/$current/start.txt";ipmitool sel elist > "$base/cases/$current/sel_before.txt"; }
run(){
 local label=$1;shift
 printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n'
 local rc;set +e
 timeout 45 ps3cli "$@" > "$base/cases/$current/$label.txt" 2>&1;rc=$?
 set -e
 cat "$base/cases/$current/$label.txt"
 printf '%s\n' "$rc" > "$base/cases/$current/$label.exit"
 if [[ "$*" == '/c1 /vall show all' ]] && grep -q 'Description = VD not found' "$base/cases/$current/$label.txt";then
  echo 'QUERY_RESULT=EMPTY_VD_INVENTORY';return 0
 fi
 [[ $rc == 0 ]] && grep -Eq 'Status *= *Success' "$base/cases/$current/$label.txt"
}
end_case(){ date -Is > "$base/cases/$current/end.txt";ipmitool sel elist > "$base/cases/$current/sel_after.txt";echo "$1" > "$base/cases/$current/result.txt";echo "CASE_RESULT=$current:$1"; }
finish(){ local rc=$?;trap - EXIT;date -Is > "$base/end.txt";echo "$rc" > "$base/script_exit.txt";echo "SCRIPT_EXIT_CODE=$rc"; }
trap finish EXIT
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
ps3cli /c1 show all > "$base/baseline/controller.txt"
grep -q 'Product Name *= *3260-10i 4G' "$base/baseline/controller.txt"
grep -q 'PCI Address *= *0000:41:00.1' "$base/baseline/controller.txt"
if findmnt -rn -o SOURCE | grep -Eq '^/dev/sd[b-z]';then echo 'STOP_MOUNTED_DATA_DISK';exit 4;fi
ps3cli /c1 /vall show all > "$base/baseline/vds.txt" || true
ps3cli /c1 /e0 /sall show all > "$base/baseline/pds.txt"
ps3cli /c3 /vall show all > "$base/baseline/18i_vds.txt"
ps3cli /c1 show patrolread > "$base/baseline/patrol.txt"
ipmitool sel elist > "$base/baseline/sel.txt"
if grep -q '/c1/v[0-9]' "$base/baseline/vds.txt";then echo 'STOP_UNEXPECTED_VD_ON_RESUME';exit 6;fi
grep -q 'Description = VD not found' "$base/baseline/vds.txt"
case_begin prepare_authorized_disks
run empty_inventory /c1 /vall show all
end_case 'PREPARED_AFTER_AUTHORIZED_DELETION_IN_FIRST_ATTEMPT'
create(){
 local level=$1 drives=$2
 if [[ $level == 10 ]];then run create /c1 add vd r10 drives="$drives" PdPerArray=2 size=1GB name=ITEM09_R10 pdcache=off WT nora strip=64 SectorSize=512
 elif [[ $level == 50 ]];then run create /c1 add vd r50 drives="$drives" PdPerArray=3 size=1GB name=ITEM09_R50 pdcache=off WT nora strip=64 SectorSize=512
 else run create /c1 add vd "r$level" drives="$drives" size=1GB name="ITEM09_R$level" pdcache=off WT nora strip=64 SectorSize=512;fi
 run inventory /c1 /vall show all
 vd=$(sed -n 's/^    \/c1\/v\([0-9][0-9]*\):.*/\1/p' "$base/cases/$current/inventory.txt" | head -1)
 [[ -n $vd ]]
 run disable_autobgi /c1 "/v$vd" set autobgi=off
 run create_readback /c1 "/v$vd" show all
 grep -Eq "\|[0-9]+/[0-9]+ *\|RAID$level *\|Optl *\|" "$base/cases/$current/create_readback.txt"
}
for spec in '0 0:0-1' '1 0:0-1' '5 0:0-2' '10 0:0-3' '50 0:0-5';do
 read -r level drives <<< "$spec"
 case_begin "raid${level}_create_modify_delete"
 if create "$level" "$drives";then
  status=PASS
  for parameter in 'name=ITEM09_CHANGED' 'wrcache=WB' 'wrcache=WT' 'rdcache=RA' 'rdcache=NoRA' 'pdcache=on' 'pdcache=off' 'accesspolicy=RO' 'accesspolicy=RW' 'autobgi=on' 'autobgi=off' 'maxiosize=128' 'maxiosize=Default' 'unmap=on' 'unmap=off' 'hidden=on' 'hidden=off' 'emulationType=1' 'emulationType=0';do
   label=$(echo "$parameter" | tr '=:' '__')
   if run "set_$label" /c1 "/v$vd" set "$parameter";then run "readback_$label" /c1 "/v$vd" show all || status=FAIL_READBACK;else status=FAIL_PARAMETER;fi
  done
  run delete /c1 "/v$vd" del force
  run delete_readback /c1 /vall show all
  if grep -q "/c1/v$vd:" "$base/cases/$current/delete_readback.txt";then status=FAIL_DELETE_READBACK;fi
  end_case "$status"
 else
  end_case FAIL_CREATE
  run cleanup_inventory /c1 /vall show all
  for badvd in $(sed -n 's/^    \/c1\/v\([0-9][0-9]*\):.*/\1/p' "$base/cases/$current/cleanup_inventory.txt");do run cleanup /c1 "/v$badvd" del force;done
 fi
done
case_begin states_ug_jbod_hs
state_result=PASS
for spec in 'jbod:set jbod' 'good:set good force' 'hs:add hotsparedrive' 'remove_hs:delete hotsparedrive';do
 label=${spec%%:*};read -r -a args <<< "${spec#*:}"
 run "$label" /c1 /e0 /s7 "${args[@]}" || state_result=FAIL_COMMAND
 run "readback_$label" /c1 /e0 /s7 show all
 case "$label" in jbod) expected=JBOD;;good|remove_hs) expected=UGood;;hs) expected=GHS;;esac
 grep -Eq "\|0:7 *\|[0-9]+ *\|$expected *\|" "$base/cases/$current/readback_$label.txt" || state_result=FAIL_STATE
 done
end_case "$state_result"
case_begin state_offline_online
create 1 0:0-1
run offline /c1 /e0 /s0 set offline || true
run offline_disk /c1 /e0 /s0 show all
run offline_volume /c1 "/v$vd" show all
run online /c1 /e0 /s0 set online || true
run online_disk /c1 /e0 /s0 show all
run online_volume /c1 "/v$vd" show all
status=PASS
if ! grep -Eq '\|0:0 *\|[0-9]+ *\|Offline *\|' "$base/cases/$current/offline_disk.txt";then status=FAIL_OFFLINE_STATE;fi
if ! grep -Eq '\|0:0 *\|[0-9]+ *\|Online *\|' "$base/cases/$current/online_disk.txt";then status=FAIL_ONLINE_STATE;fi
end_case "$status"
case_begin locate_physical
run start /c1 /e0 /s1 start locate;sleep 2;run stop /c1 /e0 /s1 abort locate
run readback /c1 /e0 /s1 show all;end_case 'PASS_COMMAND;ACTUAL_LED_OPERATOR_CHECK'
case_begin locate_logical
run start /c1 "/v$vd" start locate;sleep 2;run stop /c1 "/v$vd" abort locate
run readback /c1 "/v$vd" show all;end_case 'PASS_COMMAND;ACTUAL_LED_OPERATOR_CHECK'
case_begin locate_jbod
run prepare_jbod /c1 /e0 /s7 set jbod
run start /c1 /e0 /s7 start locate;sleep 2;run stop /c1 /e0 /s7 abort locate
run readback /c1 /e0 /s7 show all;end_case 'PASS_COMMAND;ACTUAL_LED_OPERATOR_CHECK'
case_begin erase_logical
if run start /c1 "/v$vd" start erase simple;then
 sleep 8
 run progress /c1 "/v$vd" show erase || true
 run events /c1 show events || true
 run stop_if_active /c1 "/v$vd" abort erase || true
 run stopped /c1 "/v$vd" show erase || true
 end_case 'START_SUCCESS;CHECK_NATIVE_COMPLETION_OR_RUNNING_STATE'
else end_case FAIL_START;fi
case_begin erase_jbod
if run start /c1 /e0 /s7 start erase simple;then
 sleep 5;run progress /c1 /e0 /s7 show erase
 run stop /c1 /e0 /s7 abort erase;run stopped /c1 /e0 /s7 show erase
 end_case 'START_SUCCESS;CHECK_RUNNING_STATE'
else end_case 'FAIL_DIRECT_JBOD_ERASE';fi
case_begin erase_physical
run prepare_ug /c1 /e0 /s7 set good force
if run start /c1 /e0 /s7 start erase simple;then
 sleep 8;run progress /c1 /e0 /s7 show erase
 run stop /c1 /e0 /s7 abort erase;run stopped /c1 /e0 /s7 show erase
 grep -q '|In Progress' "$base/cases/$current/progress.txt" && grep -q 'Not in Progress' "$base/cases/$current/stopped.txt" && end_case PASS_COMMAND_FUNCTION || end_case FAIL_RUNNING_OR_STOPPED_STATE
else end_case FAIL_START;fi
case_begin patrol_physical_logical_jbod
run prepare_jbod /c1 /e0 /s7 set jbod
run start /c1 start patrolread || true
sleep 8
run controller_progress /c1 show patrolread
run all_disk_progress /c1 /e0 /sall show patrolread
run jbod_progress /c1 /e0 /s7 show patrolread
run pause /c1 pause patrolread || true
run paused /c1 show patrolread
run resume /c1 resume patrolread || true
run resumed /c1 show patrolread
run stop /c1 abort patrolread
run stopped /c1 show patrolread
run all_disks_stopped /c1 /e0 /sall show patrolread
end_case 'CHECK_OBJECT_SPECIFIC_RUNNING_STATES;COMMAND_FUNCTION_CRITERION'
case_begin rebuild_fixture_preparation
run clear_test_volume /c1 "/v$vd" del force
run restore_slot7_ug /c1 /e0 /s7 set good force
run fixture_inventory /c1 /e0 /sall show all
# Convert only authorized non-member UGood/JBOD disks; no 18i action.
for slot in 0 1;do
 run "fixture_state_$slot" /c1 /e0 "/s$slot" show all
 if grep -Eq "\|0:$slot *\|[0-9]+ *\|JBOD *\|" "$base/cases/$current/fixture_state_$slot.txt";then run "fixture_good_$slot" /c1 /e0 "/s$slot" set good force;fi
done
create 1 0:0-1
run fixture_init /c1 "/v$vd" start init || true
sleep 8
run fixture_init_readback /c1 "/v$vd" show init
run fixture_final_vd /c1 "/v$vd" show all
run fixture_final_pds /c1 /e0 /sall show all
ipmitool sel elist > "$base/rebuild_sel_baseline.txt"
echo "$vd" > "$base/rebuild_vd_id.txt"
end_case 'READY_FOR_OPERATOR_PHYSICAL_PULL;SLOT0_SERIAL_PPH9YBXP'
ps3cli /c3 /vall show all > "$base/18i_vds_after.txt"
echo 'WAIT_OPERATOR_PHYSICAL_PULL' > "$base/STATUS.txt"
echo 'SHORT_TESTS_COMPLETE;WAIT_OPERATOR_PHYSICAL_PULL_SLOT0_SERIAL_PPH9YBXP'