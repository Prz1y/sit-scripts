#!/bin/bash
base=/root/raid10i_spare_rebuild_20261021/driver_reload_20261022_run1
cat "$base/execution.txt"
ls -l "$base"
if [ -f "$base/live_precheck.txt" ];then grep -E 'Virtual Drives Count|Physical Drives Count|65:' "$base/live_precheck.txt";fi
cat /sys/module/ps3stor/version

