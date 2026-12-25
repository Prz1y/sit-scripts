#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_item09_os_85_20261014_round2
out="$base/cases/rebuild_physical_pull"
mkdir -p "$out/samples"
exec > >(tee "$out/monitor_terminal.txt") 2>&1
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 3
ps3cli /c1 /v1 show all > "$out/before_vd.txt"
ps3cli /c1 /e0 /s0 show all > "$out/before_target.txt"
grep -q 'ITEM09_REBUILD' "$out/before_vd.txt" || exit 4
grep -q 'SN *= *PPH9YBXP' "$out/before_target.txt" || exit 5
ipmitool sel elist > "$out/sel_before.txt"
date -Is > "$out/start.txt"
echo WAIT_PHYSICAL_PULL > "$out/STATUS.txt"
removed=0;inserted=0;seen_rebuild=0;degraded=0;counter=0;deadline=$((SECONDS+1800))
while (( SECONDS < deadline ));do
 counter=$((counter+1));sample=$(printf '%s/samples/%06d.txt' "$out" "$counter")
 {
  date -Is
  echo 'VD_STATE';timeout 10 ps3cli /c1 /v1 show
  echo 'PD_STATE';timeout 10 ps3cli /c1 /e0 /s0 show
  echo 'PD_REBUILD';timeout 10 ps3cli /c1 /e0 /s0 show rebuild
 } > "$sample" 2>&1
 if grep -Eq '\|[0-9]+/[0-9]+ *\|RAID1 *\|(Dgrd|Pdgd)' "$sample";then degraded=1;fi
 if [[ $removed == 0 ]] && ! grep -Eq '\|0:0 *\|[0-9]+ *\|(Online|Offline|Rbld|UGood|Foreign|UBad) *\|' "$sample" && [[ $degraded == 1 ]];then
  removed=1;cp "$sample" "$out/pull_detected.txt";ps3cli /c1 /v1 show all > "$out/degraded_vd.txt";ipmitool sel elist > "$out/sel_after_pull.txt"
  echo 'PHYSICAL_PULL_DETECTED;WAIT_REINSERT';echo WAIT_REINSERT > "$out/STATUS.txt"
 fi
 if [[ $removed == 1 && $inserted == 0 ]] && grep -Eq '\|0:0 *\|[0-9]+ *\|(Online|Rbld|UGood|Foreign|UBad) *\|' "$sample";then
  inserted=1;cp "$sample" "$out/reinsert_detected.txt";echo 'PHYSICAL_REINSERT_DETECTED';echo CAPTURING_REBUILD > "$out/STATUS.txt"
 fi
 if [[ $inserted == 1 ]] && (grep -Eq '\|0:0 *\|[0-9]+ *\|Rbld *\|' "$sample" || grep -Eq '\|/c1/e0/s0 *\|[^|]*\|In Progress' "$sample");then
  seen_rebuild=1
  [[ -f "$out/rebuild_running.txt" ]] || { cp "$sample" "$out/rebuild_running.txt";ps3cli /c1 /v1 show all > "$out/rebuilding_vd.txt";ps3cli /c1 /e0 /s0 show all > "$out/rebuilding_pd.txt";echo 'REBUILD_RUNNING_CAPTURED'; }
 fi
 if [[ $inserted == 1 ]] && grep -Eq '\|[0-9]+/[0-9]+ *\|RAID1 *\|Optl *\|' "$sample" && grep -Eq '\|0:0 *\|[0-9]+ *\|Online *\|' "$sample";then
  cp "$sample" "$out/final_state.txt"
  ps3cli /c1 /v1 show all > "$out/final_vd.txt"
  ps3cli /c1 /e0 /s0 show all > "$out/final_pd.txt"
  ps3cli /c1 show events > "$out/controller_events_after.txt"
  ipmitool sel elist > "$out/sel_after.txt"
  echo "REMOVED=$removed;DEGRADED=$degraded;REINSERTED=$inserted;REBUILD_RUNNING_SEEN=$seen_rebuild;FINAL_OPTIMAL=1" > "$out/result.txt"
  echo REBUILD_COMPLETE_REVIEW_REQUIRED > "$out/STATUS.txt"
  date -Is > "$out/end.txt";echo 'FINAL_OPTIMAL_CAPTURED';exit 0
 fi
 if [[ $inserted == 1 ]];then sleep 0.2;else sleep 1;fi
done
echo 'PENDING_OPERATOR_OR_REBUILD;TIMEOUT_NO_MUTATION' > "$out/STATUS.txt"
date -Is > "$out/end.txt"
exit 2