#!/bin/bash
p=/root/raid10i_spare_rebuild_20261021
pid=$(cat "$p/disk_fw_same_20261022.pid")
ps -p "$pid" -o pid,etime,args || true
tail -20 "$p/disk_fw_same_20261022_resume.txt"
if [ -f "$p/disk_fw_same_20261022/exit.txt" ];then cat "$p/disk_fw_same_20261022/exit.txt";fi

