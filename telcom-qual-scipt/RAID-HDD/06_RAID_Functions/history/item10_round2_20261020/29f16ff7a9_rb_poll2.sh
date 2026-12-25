#!/bin/bash
set -u
out=/root/raid10i_item10_os_20261020/rebuild_capture
end=$((SECONDS+150))
while [ $SECONDS -lt $end ]; do
  ts=$(date +%H:%M:%S)
  v=$(ps3cli /c1 /v0 show 2>/dev/null | grep -oE '\|0/0 +\|RAID1 +\|[A-Za-z]+' | head -1)
  p=$(ps3cli /c1 /e0 /s0 show 2>/dev/null | grep -oE '\|0:0 +\|23 +\|[A-Za-z]+' | head -1)
  r=$(ps3cli /c1 /e0 /s0 show rebuild 2>/dev/null | grep -oE '(In Progress\|[0-9]+%|Not in Progress)' | head -1)
  echo "[$ts] $v $p rebuild:$r" >> "$out/poll2.log"
  echo "$r" | grep -q "In Progress" && echo "REBUILD_CAUGHT" >> "$out/poll2.log"
  sleep 1
done
