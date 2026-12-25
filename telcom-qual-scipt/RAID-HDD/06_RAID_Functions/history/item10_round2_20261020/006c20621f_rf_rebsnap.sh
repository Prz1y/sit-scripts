#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
printf 'SNAP_AT='; date -Is
timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c '
import json,sys
d=json.load(sys.stdin); raw=d.get("data"); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get("slot")==0:
        print("SLOT0_BMC_VIEW:", {k:drv.get(k) for k in ("dev_id","slot","state","serial_num","rebuild_progress") if k in drv})
        break
'
timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllLDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c '
import json,sys
d=json.load(sys.stdin); raw=d.get("data"); obj=json.loads(raw) if isinstance(raw,str) else raw
for ld in obj:
    print("LD:", ld.get("ld_name"), "state:", ld.get("state"), "rebuild_progress:", ld.get("rebuild_progress"))
'
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
