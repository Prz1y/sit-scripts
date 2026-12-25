#!/bin/bash
set -u
out=/root/raid10i_item10_os_20261020/rebuild_capture
mkdir -p "$out"
rm -f "$out/poll4.log"
# background poller (in-band, 1s)
(
  end=$((SECONDS+600))
  while [ $SECONDS -lt $end ]; do
    ts=$(date +%H:%M:%S)
    v0=$(ps3cli /c1 /v0 show 2>/dev/null | grep -oE '\|0/0 +\|RAID1 +\|[A-Za-z]+' | head -1)
    v2=$(ps3cli /c1 /v2 show 2>/dev/null | grep -oE '\|0/2 +\|RAID1 +\|[A-Za-z]+' | head -1)
    p=$(ps3cli /c1 /e0 /s0 show 2>/dev/null | grep -oE '\|0:0 +\|23 +\|[A-Za-z]+' | head -1)
    r=$(ps3cli /c1 /e0 /s0 show rebuild 2>/dev/null | grep -oE 'In Progress\|[0-9]+%|Not in Progress' | head -1)
    echo "[$ts] $v0 $v2 $p rebuild:$r" >> "$out/poll4.log"
    sleep 1
  done
) &
POLLER=$!
sleep 1
# trigger state 20 (rebuild candidate) on offline s0
printf 'TRIGGER dev=23 state=20 AT='; date -Is
timeout 60 curl -sk -X POST "https://10.8.149.206/com/oembmc/controller/raid/entry/action/SetPhysicalDeviceState" \
  -H "X-Auth-Token: $(timeout 20 curl -sk -X POST https://10.8.149.206/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D /tmp/h4 -o /dev/null; awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' /tmp/h4)" \
  -H 'Content-Type: application/json' -d '{"data":[1,23,20]}' -w "\nHTTP=%{http_code}\n" | head -c 300
rm -f /tmp/h4
sleep 45
echo "=== poll4 log (transitions) ==="
grep -nE "Rbld|In Progress|Optl|Onln|Online" "$out/poll4.log" | head -10
tail -4 "$out/poll4.log"
kill $POLLER 2>/dev/null
echo STATE20_PROBE_DONE
