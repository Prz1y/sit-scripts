#!/bin/bash
set -u
out=/root/raid10i_item10_os_20261020/rebuild_capture
mkdir -p "$out"
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
end=$((SECONDS+180))
n=0
while [ $SECONDS -lt $end ]; do
  n=$((n+1))
  cli=$(ps3cli /c1 /v0 show all 2>/dev/null | grep -E '^\s+\|0/0 ' | head -1)
  rb=$(ps3cli /c1 /e0 /s0 show rebuild 2>/dev/null | grep -E '^\s+\|/c1/e0/s0' | head -1)
  ldp=$(timeout 15 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllLDInfo" \
    -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' 2>/dev/null | grep -oE '"rebuild_progress":\s*[0-9]+' | head -1)
  lds=$(timeout 15 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllLDInfo" \
    -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' 2>/dev/null | grep -oE '"state":\s*[0-9]+' | head -1)
  echo "[$(date -Is)] n=$n CLI_VD: $cli | CLI_RB: $rb | BMC $ldp $lds" >> "$out/poll.log"
  case "$cli" in *Optl*) [ $n -gt 2 ] && break;; esac
  sleep 2
done
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo POLL_DONE >> "$out/poll.log"
