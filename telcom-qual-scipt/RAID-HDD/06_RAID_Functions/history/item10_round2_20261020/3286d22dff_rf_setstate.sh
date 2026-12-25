#!/bin/bash
set -u
DEV=${1:?dev_id}
STATE=${2:?state}
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
printf 'OOB_SET dev=%s state=%s AT=' "$DEV" "$STATE"; date -Is
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalDeviceState" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' \
  -d "{\"data\":[1,$DEV,$STATE]}" -w "\nHTTP=%{http_code}\n" | head -c 400
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo API_CALL_DONE
