#!/bin/bash
set -u
DEV=${1:?dev}
ONOFF=${2:?1_or_0}
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalManageStartStopLocate" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "{\"data\":[1,$DEV,0,$ONOFF]}" \
  -w "\nHTTP=%{http_code}\n" | head -c 200
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo "LOCATE_SENT dev=$DEV flag=$ONOFF"
