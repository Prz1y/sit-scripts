#!/bin/bash
set -u
BODY=${1:?body}
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
printf 'CREATE_AT='; date -Is
timeout 90 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/CreateVirtualDrive" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "$BODY" -w "\nHTTP=%{http_code}\n" | head -c 500
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo
