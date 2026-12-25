#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_spare_rebuild_20261021
cd "$base"
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
mkdir -p ghs/observe
if [[ -e ghs/observer.pid ]] && kill -0 "$(cat ghs/observer.pid)" 2>/dev/null; then echo OBSERVER_ALREADY_RUNNING; else
  nohup bash "$base/observe_ghs.sh" > ghs/observer_terminal.txt 2>&1 < /dev/null &
  echo "$!" > ghs/observer.pid
fi
sleep 1
ps -p "$(cat ghs/observer.pid)" -o pid,ppid,lstart,args
ps3cli /c1 /v0 show
ps3cli /c1 /e65 /s13 show
cat ghs/observe/observer_start.txt
