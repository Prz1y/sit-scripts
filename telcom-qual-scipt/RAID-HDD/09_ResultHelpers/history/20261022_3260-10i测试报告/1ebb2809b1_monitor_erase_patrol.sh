#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_erase_patrol_20261013_1728
mkdir -p "$base/monitor" "$base/completed"
exec > >(tee "$base/monitor/terminal_raw.txt") 2>&1
trap 'rc=$?;echo "$rc" > "$base/monitor/exit.txt";date -Is > "$base/monitor/end.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 show all > "$base/monitor/controller_initial.txt"
grep -q 'Serial Number *= *P02010060AS14347' "$base/monitor/controller_initial.txt"
run() {
 local label=$1;shift
 printf '\n[%s] COMMAND=' "$(date -Is)";printf '%q ' ps3cli "$@";printf '\n'
 ps3cli "$@" | tee "$base/monitor/$label.txt"
 grep -Eq 'Status *= *Success' "$base/monitor/$label.txt"
}
# Restore the original RAID0 capacity while the separate physical disk erases.
run delete_small_r0 /c1 /v0 del force
run restore_r0 /c1 add vd r0 drives=65:4-5 size=44702GB name=RAID0 pdcache=off WT nora strip=64 SectorSize=512
run restore_r0_autobgi /c1 /v0 set autobgi=on
ps3cli /c1 /v0 show all > "$base/monitor/restored_r0.txt"
date -Is > "$base/monitor/start.txt"
for ((round=0;round<288;round++));do
 stamp=$(date +%Y%m%d_%H%M%S)
 echo "ROUND=$round TIME=$(date -Is)"
 ps3cli /c1 /e65 /s6 show erase | tee "$base/monitor/erase_$stamp.txt"
 ps3cli /c1 show patrolread | tee "$base/monitor/patrol_$stamp.txt"
 ps3cli /c1 /e65 /sall show patrolread > "$base/monitor/patrol_drives_$stamp.txt"
 ps3cli /c1 show events type=latest count=2000 > "$base/monitor/events_$stamp.txt"
 awk 'BEGIN{RS="\n\n"} /Erase completed on PD 25\(e65\/s6\)/ && /2026-10-1[34]/ {print $0 "\n"}' "$base/monitor/events_$stamp.txt" > "$base/monitor/erase_completion_candidate.txt"
 if [[ ! -f "$base/completed/physical_erase.txt" && -s "$base/monitor/erase_completion_candidate.txt" ]];then
  cp "$base/monitor/erase_completion_candidate.txt" "$base/completed/physical_erase.txt"
  cp "$base/monitor/erase_$stamp.txt" "$base/completed/physical_erase_final_status.txt"
  # A confirmed native completion event gates restoration, never inactive status alone.
  run restore_slot7_ug /c1 /e65 /s7 set good force
  run restore_r1 /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512
  run restore_r1_autobgi /c1 /v1 set autobgi=off
  ps3cli /c1 /vall show all > "$base/completed/restored_vds.txt"
  ps3cli /c1 /e65 /sall show all > "$base/completed/restored_pds.txt"
  ipmitool sel elist > "$base/completed/sel_after_erase.txt"
  dmesg --ctime > "$base/completed/dmesg_after_erase.txt"
  date -Is > "$base/completed/restoration_time.txt"
 fi
 iterations=$(awk -F'|' '/PR Iterations Completed/ {gsub(/ /,"",$3);print $3}' "$base/monitor/patrol_$stamp.txt")
 if [[ "$iterations" =~ ^[0-9]+$ ]] && ((iterations>2)) && [[ ! -f "$base/completed/patrol_iteration.txt" ]];then
  cp "$base/monitor/patrol_$stamp.txt" "$base/completed/patrol_iteration.txt"
  cp "$base/monitor/patrol_drives_$stamp.txt" "$base/completed/patrol_drives_final.txt"
  cp "$base/monitor/events_$stamp.txt" "$base/completed/events_at_patrol_completion.txt"
  ipmitool sel elist > "$base/completed/sel_after_patrol.txt"
  date -Is > "$base/completed/patrol_completion_time.txt"
 fi
 if [[ -f "$base/completed/restoration_time.txt" && -f "$base/completed/patrol_iteration.txt" ]];then
  echo 'ERASE_AND_PATROL_COMPLETED=YES';exit 0
 fi
 sleep 600
done
echo 'TIME_LIMIT_REACHED=48H; unresolved operations remain pending';exit 2