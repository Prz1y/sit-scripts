#!/bin/bash
p=/root/raid10i_spare_rebuild_20261021/disk_fw_same_20261022
ps -eo pid,ppid,etime,comm,args | awk '$4=="ps3cli" || $2==79156 {print}'
find "$p" -maxdepth 2 -name end.txt -print
find "$p/upgrade03/after" -maxdepth 1 -type f -printf '%f %s\n'
