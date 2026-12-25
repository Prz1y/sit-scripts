#!/bin/bash
set -Eeuo pipefail
p=/root/raid10i_spare_rebuild_20261021
nohup bash "$p/fw_resume.sh" > "$p/disk_fw_same_20261022_resume.txt" 2>&1 < /dev/null &
pid=$!;echo "$pid" > "$p/disk_fw_same_20261022.pid"
sleep 2;ps -p "$pid" -o pid,etime,args
