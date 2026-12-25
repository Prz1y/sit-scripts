#!/bin/bash
set -u
export LC_ALL=C
BMC=https://10.8.149.206
base=/root/raid10i_row21_20261020
tok=""; loc=""
login(){ hdr=$(mktemp); timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
  tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
  loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr"); rm -f "$hdr"; }
logout(){ [ -n "${loc:-}" ] && timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null; }
led(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c "
import json,sys
d=json.load(sys.stdin); raw=d.get('data'); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get('slot')==$1:
        print('BMC slot$1 led_status=', drv.get('led_status'))
        break"; }
ldled(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllLDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c "
import json,sys
d=json.load(sys.stdin); raw=d.get('data'); obj=json.loads(raw) if isinstance(raw,str) else raw
for ld in obj:
    if ld.get('dev_id')==$1:
        print('BMC ld$1 led_status=', ld.get('led_status'))
        break"; }
act(){ timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/$1" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "$2" -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+' | head -1; }
echo "=== LOCATE VERIFY ==="
login
echo "-- V1 settled led for s0 (after earlier stop):"; led 0
echo "-- V2 OOB virtual locate START v0:"; act SetVirtualManageStartStopLocate '{"data":[1,0,0,1]}'
sleep 6; ldled 0
echo "-- V3 OOB virtual locate STOP v0:"; act SetVirtualManageStartStopLocate '{"data":[1,0,0,0]}'
sleep 6; ldled 0
echo "-- V4 CLI calibrate: s2 JBOD? (state check)"; ps3cli /c1 /e0 /s2 show all | grep -E '^\s+\|0:2 ' | head -1
ps3cli /c1 /e0 /s2 start locate >/dev/null 2>&1; sleep 6; led 2
ps3cli /c1 /e0 /s2 abort locate >/dev/null 2>&1; sleep 6; led 2
echo "-- V5 settle: ensure all locate off (OOB stop s0 again)"
act SetPhysicalManageStartStopLocate '{"data":[1,23,0,0]}'
sleep 6; led 0
logout
echo VERIFY_DONE
