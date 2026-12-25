#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ps3cli_erase_only_20261014_0900
mkdir -p "$base/monitor"
exec > "$base/monitor/terminal_raw.txt" 2>&1
trap 'rc=$?;echo "$rc" > "$base/monitor/exit.txt";date -Is > "$base/monitor/end.txt"' EXIT
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
ps3cli /c1 /e65 /s6 show all > "$base/monitor/target.txt"
grep -q '66JP6XEL' "$base/monitor/target.txt"
baseline=$(awk '/^SeqNum/ {print $3}' "$base/before/event_baseline.txt" | tail -1)
[[ "$baseline" =~ ^0x[0-9a-fA-F]+$ ]]
while true;do
 stamp=$(date +%Y%m%d_%H%M%S)
 echo "SNAPSHOT=$(date -Is)"
 ps3cli /c1 /e65 /s6 show erase > "$base/monitor/erase_$stamp.txt"
 ps3cli /c1 show events type=latest count=2000 > "$base/monitor/events_$stamp.txt"
 awk 'BEGIN{RS="\n\n"} /Erase completed on PD 25\(e65\/s6\)/ {print $0 "\n"}' "$base/monitor/events_$stamp.txt" > "$base/monitor/completion_candidate.txt"
 seq=$(awk '/^SeqNum/ {print $3}' "$base/monitor/completion_candidate.txt" | tail -1)
 if [[ "$seq" =~ ^0x[0-9a-fA-F]+$ ]] && ((seq>baseline));then
  cp "$base/monitor/completion_candidate.txt" "$base/completed/native_completion.txt"
  cp "$base/monitor/erase_$stamp.txt" "$base/completed/final_erase_status.txt"
  ps3cli /c1 /e65 /s6 show all > "$base/completed/target_before_restore.txt"
  grep -q '66JP6XEL' "$base/completed/target_before_restore.txt"
  grep -Eq '\|65:6 *\|25 *\|UGood *\|' "$base/completed/target_before_restore.txt"
  ps3cli /c1 add vd r1 drives=65:6-7 size=22351GB name=RAID1 pdcache=off WT nora strip=64 SectorSize=512 | tee "$base/completed/restore_r1.txt"
  grep -Eq 'Status *= *Success' "$base/completed/restore_r1.txt"
  ps3cli /c1 /v1 set autobgi=off | tee "$base/completed/restore_autobgi.txt"
  grep -Eq 'Status *= *Success' "$base/completed/restore_autobgi.txt"
  ps3cli /c1 /vall show all > "$base/completed/vds.txt"
  ps3cli /c1 /e65 /sall show all > "$base/completed/pds.txt"
  ipmitool sel elist > "$base/completed/sel.txt"
  dmesg --ctime > "$base/completed/dmesg.txt"
  date -Is > "$base/completed/restoration_time.txt"
  echo 'PHYSICAL_ERASE_COMPLETE_AND_RAID1_RECREATED=YES';exit 0
 fi
 sleep 600
done