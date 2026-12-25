#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
echo "TOKEN_LEN=${#tok}"
for AUTH in "X-Auth-Token: $tok" ; do
  echo "=== GetControllerConfig with $AUTH"
  timeout 20 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/GetControllerConfig" \
    -H "$AUTH" -H 'Content-Type: application/json' -d '{}' -w "\nHTTP=%{http_code}\n" | head -c 600
  echo
done
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo API_TEST_DONE
