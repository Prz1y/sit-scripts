#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p os_noio_retry/observe
[[ ! -e os_noio_retry/observe/observer_active ]] || exit 41
printf '%s\n' "$$" > os_noio_retry/observe/observer_active
trap 'rm -f os_noio_retry/observe/observer_active; date -Is > os_noio_retry/observe/observer_end.txt' EXIT
date -Is > os_noio_retry/observe/observer_start.txt
ipmitool sel elist > os_noio_retry/observe/sel_start.txt
ps3cli /c1 show events type=latest count=80 > os_noio_retry/observe/events_start.txt
previous=''
for ((i=0;i<720;i++)); do
  stamp=$(date +%Y%m%d_%H%M%S)
  date -Is > os_noio_retry/observe/heartbeat.txt
  ps3cli /c1 /v0 show > "os_noio_retry/observe/${stamp}_v0.txt" 2>&1 || true
  ps3cli /c1 /e65 /sall show > "os_noio_retry/observe/${stamp}_pd.txt" 2>&1 || true
  ps3cli /c1 /e65 /s13 show rebuild > "os_noio_retry/observe/${stamp}_rebuild.txt" 2>&1 || true
  state=$(cat "os_noio_retry/observe/${stamp}_v0.txt" "os_noio_retry/observe/${stamp}_pd.txt" | grep -E '^[[:space:]]*\|[0-9]' | sha256sum | awk '{print $1}')
  if [[ "$state" != "$previous" ]]; then
    date -Is >> os_noio_retry/observe/transitions.txt
    cat "os_noio_retry/observe/${stamp}_v0.txt" "os_noio_retry/observe/${stamp}_pd.txt" >> os_noio_retry/observe/transitions.txt
    ipmitool sel elist > "os_noio_retry/observe/${stamp}_sel.txt" 2>&1 || true
    ps3cli /c1 show events type=latest count=80 > "os_noio_retry/observe/${stamp}_events.txt" 2>&1 || true
    previous=$state
  fi
  [[ ! -e os_noio_retry/observe/stop_requested ]] || break
  sleep 5
done
ipmitool sel elist > os_noio_retry/observe/sel_end.txt
ps3cli /c1 show events type=latest count=100 > os_noio_retry/observe/events_end.txt
