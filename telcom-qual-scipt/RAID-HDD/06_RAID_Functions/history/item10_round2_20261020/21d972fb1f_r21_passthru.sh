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
act(){ timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/$1" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "$2" -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+' | head -1; }
led(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c "
import json,sys
d=json.load(sys.stdin); raw=d.get('data'); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get('slot')==$1:
        print('BMC slot$1:', {k:drv.get(k) for k in ('state','led_status')})
        break"; }
echo "=== PASSTHROUGH LOCATE CLEAN PASS ==="
login
ps3cli /c1 /e0 /s2 delete hotsparedrive | grep -E "Status" | head -1; sleep 6
echo "P1 s2 -> JBOD (state 64):"; act SetPhysicalDeviceState '{"data":[1,22,64]}'
sleep 8; led 2
echo "P2 OOB locate START s2:"; act SetPhysicalManageStartStopLocate '{"data":[1,22,0,1]}'
sleep 8; led 2
echo "P3 CLI cross-calibrate: s2 start locate"; ps3cli /c1 /e0 /s2 start locate 2>&1 | grep -E "Status" | head -1
sleep 6; led 2
echo "P4 OOB locate STOP s2:"; act SetPhysicalManageStartStopLocate '{"data":[1,22,0,0]}'
sleep 8; led 2
echo "P5 restore: UGood(0) + HS"
act SetPhysicalDeviceState '{"data":[1,22,0]}'
sleep 6
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalManageHotSpare" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1,22,0]}' -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+' | head -1
sleep 8
ps3cli /c1 /e0 /s2 show all | grep -E '^\s+\|0:2 ' | head -1
logout
echo PASSTHRU_DONE
