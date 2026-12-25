#!/bin/bash
set -u
cd -- "$(dirname -- "$0")" || exit 1
printf 'start_time=%s
' "$(date -Is)" > monitor_state.txt
nvme list > before_nvme_list.txt 2>&1
ipmitool sel time get > before_sel_time.txt 2>&1
ipmitool sel elist > before_sel.txt 2>&1
ipmitool sdr elist > before_sdr.txt 2>&1
for d in /dev/nvme[0-3]; do nvme smart-log "$d" > "before_$(basename "$d")_smart.txt" 2>&1; done
last_map=''
last_sel=''
for ((i=0;i<360;i++)); do
  map=$(for x in /sys/class/nvme/nvme*; do [ -d "$x" ] || continue; printf '%s|' "$(basename "$x")"; tr -d ' \n' < "$x/serial"; printf '|%s\n' "$(readlink -f "$x/device")"; done)
  sel=$(timeout 15 ipmitool sel elist 2>&1)
  if [[ "$map" != "$last_map" || "$sel" != "$last_sel" ]]; then
    { printf '\n=== %s ===\n' "$(date -Is)"; printf '%s\n' "$map"; printf '%s\n' "$sel"; } >> transitions.log
    last_map=$map
    last_sel=$sel
  fi
  printf 'last_poll=%s\npoll=%s/360\n' "$(date -Is)" "$i" > heartbeat.txt
  sleep 10
done
printf 'end_time=%s\nexit_code=0\n' "$(date -Is)" >> monitor_state.txt
