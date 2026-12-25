#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p ghs/observe
[[ ! -e ghs/observe/observer_active ]] || exit 41
printf '%s\n' "$$" > ghs/observe/observer_active
trap 'rm -f ghs/observe/observer_active; date -Is > ghs/observe/observer_end.txt' EXIT
date -Is > ghs/observe/observer_start.txt
ipmitool sel elist > ghs/observe/sel_start.txt
ps3cli /c1 show events type=latest count=80 > ghs/observe/events_start.txt
previous=''
for ((i=0;i<720;i++)); do
  stamp=$(date +%Y%m%d_%H%M%S)
  date -Is > ghs/observe/heartbeat.txt
  ps3cli /c1 /v0 show > "ghs/observe/${stamp}_v0.txt" 2>&1 || true
  ps3cli /c1 /e65 /sall show > "ghs/observe/${stamp}_pd.txt" 2>&1 || true
  ps3cli /c1 /e65 /s13 show rebuild > "ghs/observe/${stamp}_rebuild.txt" 2>&1 || true
  state=$(cat "ghs/observe/${stamp}_v0.txt" "ghs/observe/${stamp}_pd.txt" | grep -E '^[[:space:]]*\|[0-9]' | sha256sum | awk '{print $1}')
  if [[ "$state" != "$previous" ]]; then
    date -Is >> ghs/observe/transitions.txt
    cat "ghs/observe/${stamp}_v0.txt" "ghs/observe/${stamp}_pd.txt" >> ghs/observe/transitions.txt
    ipmitool sel elist > "ghs/observe/${stamp}_sel.txt" 2>&1 || true
    ps3cli /c1 show events type=latest count=80 > "ghs/observe/${stamp}_events.txt" 2>&1 || true
    previous=$state
  fi
  [[ ! -e ghs/observe/stop_requested ]] || break
  sleep 5
done
ipmitool sel elist > ghs/observe/sel_end.txt
ps3cli /c1 show events type=latest count=100 > ghs/observe/events_end.txt
