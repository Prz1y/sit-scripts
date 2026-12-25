#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
try(){ printf '%s\n' "BODY=$1"; timeout 90 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/CreateVirtualDrive" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "$1" -w " HTTP=%{http_code}\n" | tr -d '\n' | head -c 260; echo; }
try '{"data":[1,"TEST_REB",1,4,0,0,102400,0,0,0,0,1,2,"~(23,0)~(24,0)"]}'
try '{"data":[1,"TEST_REB",1,4,0,0,102400,0,0,0,0,1,1,"~(23,0)~(24,0)"]}'
try '{"data":[1,"TEST_REB",1,7,0,0,102400,0,0,0,0,1,2,"~(23,0)~(24,0)"]}'
try '{"data":[1,"TEST_REB",1,4,1,0,102400,0,0,0,0,1,2,"~(23,0)~(24,0)"]}'
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo ITERATION_DONE
