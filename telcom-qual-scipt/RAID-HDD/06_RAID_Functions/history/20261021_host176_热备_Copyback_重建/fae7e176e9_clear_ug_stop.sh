#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p clear_to_ug/stopped
exec > >(tee clear_to_ug/stopped/terminal.txt) 2>&1
date -Is
for phase in workload extension; do
 p="os_io/$phase/fio.pid"
 if [[ -e "$p" ]]; then
  pid=$(cat "$p")
  if [[ -e /proc/$pid ]] && [[ $(ps -p "$pid" -o comm=) == fio ]]; then
   args=$(tr '\0' ' ' < "/proc/$pid/cmdline")
   [[ "$args" == *--filename=/dev/sdc* ]] && [[ "$args" == *raid1_rebuild_io* ]]
   printf 'STOP_TRACKED_FIO phase=%s pid=%s\n' "$phase" "$pid"
   kill -INT "$pid"
  fi
 fi
done
for ((i=0;i<30;i++)); do
 if ! pgrep -x fio >/dev/null; then break; fi
 sleep 1
done
! pgrep -x fio
for phase in ghs os_noio os_noio_retry os_io; do
 [[ ! -d "$phase/observe" ]] || touch "$phase/observe/stop_requested"
done
sleep 6
ps -eo pid,ppid,comm,args | awk '$3 ~ /^(fio|dd|badblocks|stress|stress-ng)$/ {print}'
for phase in workload extension; do
 echo "FIO_PHASE=$phase"
 if [[ -e "os_io/$phase/exit_code.txt" ]]; then cat "os_io/$phase/exit_code.txt"; fi
 if [[ -e "os_io/$phase/fio.json" ]]; then
  python3 - "os_io/$phase/fio.json" <<'PY'
import json,sys
x=json.load(open(sys.argv[1])); print('FIO_CAPTURE='+json.dumps([dict(job=j['jobname'],error=j['error'],read_bytes=j['read']['io_bytes'],write_bytes=j['write']['io_bytes']) for j in x['jobs']]))
PY
 fi
done
ps3cli /c1 /e65 /s13 show rebuild > clear_to_ug/stopped/rebuild_before_abort.txt
if grep -Eq '\|In Progress[[:space:]]*\|' clear_to_ug/stopped/rebuild_before_abort.txt; then ps3cli /c1 /e65 /s13 abort rebuild; fi
ps3cli /c1 /e65 /sall show rebuild | tee clear_to_ug/stopped/rebuild_after.txt
sync
ps3cli /c1 show preservedcache
ps3cli /c1 /vall show > clear_to_ug/stopped/vds.txt
ps3cli /c1 /e65 /sall show > clear_to_ug/stopped/pds.txt
ipmitool sel elist > clear_to_ug/stopped/sel.txt
ps3cli /c1 show events type=latest count=80 > clear_to_ug/stopped/events.txt
date -Is
