#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_item09_spare_85_20261014_1053
out="$base/rebuild"
mkdir -p "$out/samples"
exec > >(tee "$out/monitor_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 3
ps3cli /c1 /v0 show all > "$out/before_vd.txt"
ps3cli /c1 /e0 /s0 show all > "$out/before_target.txt"
ps3cli /c1 /e0 /s2 show all > "$out/before_spare.txt"
grep -q 'ITEM09_SPARE_R1' "$out/before_vd.txt" || exit 4
grep -q 'SN *= *PPH9YBXP' "$out/before_target.txt" || exit 5
grep -Eq '\|0:2 *\|[0-9]+ *\|GHS *\|' "$out/before_spare.txt" || exit 6
ipmitool sel elist > "$out/sel_before.txt"
date -Is > "$out/start.txt"
echo WAIT_OPERATOR_PULL_WITH_GHS > "$base/STATUS.txt"
removed=0;degraded=0;running=0;counter=0;deadline=$((SECONDS+3600))
while (( SECONDS < deadline ));do
 counter=$((counter+1));sample=$(printf '%s/samples/%06d.txt' "$out" "$counter")
 {
  date -Is
  echo VD_STATE;timeout 10 ps3cli /c1 /v0 show all
  echo ALL_PD_STATES;timeout 10 ps3cli /c1 /e0 /sall show
  echo REMOVED_TARGET;timeout 10 ps3cli /c1 /e0 /s0 show
  echo HOTSPARE_REBUILD;timeout 10 ps3cli /c1 /e0 /s2 show rebuild
 } > "$sample" 2>&1
 if grep -q 'Drive is not found' "$sample" && [[ $removed == 0 ]];then
  removed=1;cp "$sample" "$out/pull_detected.txt";ipmitool sel elist > "$out/sel_after_pull.txt";echo PHYSICAL_PULL_DETECTED
 fi
 if grep -Eq '\|[0-9]+/[0-9]+ *\|RAID1 *\|(Dgrd|Pdgd)' "$sample";then
  degraded=1;[[ -f "$out/degraded_state.txt" ]] || cp "$sample" "$out/degraded_state.txt"
 fi
 if [[ $removed == 1 ]] && (grep -Eq '\|0:2 *\|[0-9]+ *\|Rbld *\|' "$sample" || grep -Eq '\|/c1/e0/s2 *\|[^|]*\|In Progress' "$sample");then
  if [[ $running == 0 ]];then
   cp "$sample" "$out/rebuild_running.txt";ipmitool sel elist > "$out/sel_rebuild_running.txt";echo HOTSPARE_REBUILD_RUNNING_CAPTURED
  fi
  running=1;echo REBUILDING_ON_CONFIGURED_HOTSPARE > "$base/STATUS.txt"
 fi
 if [[ $removed == 1 && $running == 1 ]] && grep -Eq '\|[0-9]+/[0-9]+ *\|RAID1 *\|Optl *\|' "$sample" && grep -Eq '\|0:2 *\|[0-9]+ *\|Online *\|' "$sample" && grep -q 'Not in Progress' "$sample";then
  cp "$sample" "$out/completed_state.txt"
  ps3cli /c1 /v0 show all > "$out/final_vd.txt"
  ps3cli /c1 /e0 /s2 show all > "$out/final_spare_member.txt"
  ps3cli /c1 show events > "$out/controller_events_after.txt"
  ipmitool sel elist > "$out/sel_after.txt"
  echo "PHYSICAL_PULL=$removed;DEGRADED=$degraded;CONFIGURED_GHS_RUNNING=$running;FINAL_VD_OPTIMAL=1;SPARE_MEMBER_ONLINE=1" > "$out/result.txt"
  date -Is > "$out/end.txt"
  echo REBUILD_COMPLETED_AWAIT_ORIGINAL_DISK_REINSERT > "$base/STATUS.txt"
  echo HOTSPARE_REBUILD_COMPLETED;exit 0
 fi
 if [[ $removed == 1 ]];then sleep 0.5;else sleep 1;fi
done
echo PENDING_REBUILD_OR_OPERATOR_ACTION_TIMEOUT > "$base/STATUS.txt"
date -Is > "$out/end.txt"
exit 2