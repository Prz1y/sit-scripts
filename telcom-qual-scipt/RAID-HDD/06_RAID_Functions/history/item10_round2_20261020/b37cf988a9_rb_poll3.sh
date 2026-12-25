#!/bin/bash
set -u
out=/root/raid10i_item10_os_20261020/rebuild_capture
end=$((SECONDS+420))
while [ $SECONDS -lt $end ]; do
  ts=$(date +%H:%M:%S)
  v0=$(ps3cli /c1 /v0 show 2>/dev/null | grep -oE '\|0/0 +\|RAID1 +\|[A-Za-z]+' | head -1)
  v2=$(ps3cli /c1 /v2 show 2>/dev/null | grep -oE '\|0/2 +\|RAID1 +\|[A-Za-z]+' | head -1)
  p=$(ps3cli /c1 /e0 /s0 show 2>/dev/null | grep -oE '\|0:0 +\|23 +\|[A-Za-z]+' | head -1)
  r=$(ps3cli /c1 /e0 /s0 show rebuild 2>/dev/null | grep -oE '(In Progress\|[0-9]+%|Not in Progress)' | head -1)
  echo "[$ts] $v0 $v2 $p rebuild:$r" >> "$out/poll3.log"
  echo "$r" | grep -q "In Progress" && break
  sleep 1
done
while [ $SECONDS -lt $end ]; do
  ts=$(date +%H:%M:%S)
  v2=$(ps3cli /c1 /v2 show 2>/dev/null | grep -oE '\|0/2 +\|RAID1 +\|[A-Za-z]+' | head -1)
  r=$(ps3cli /c1 /e0 /s0 show rebuild 2>/dev/null | grep -oE '(In Progress\|[0-9]+%|Not in Progress)' | head -1)
  echo "[$ts] $v2 s0rebuild:$r" >> "$out/poll3.log"
  echo "$r" | grep -q "Not in Progress" && break
  sleep 3
done
echo POLL3_DONE >> "$out/poll3.log"
