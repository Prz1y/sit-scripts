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
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "$2" -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+|HTTP=[0-9]+' | tr '\n' ' '; echo; }
led(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c "
import json,sys
d=json.load(sys.stdin); raw=d.get('data'); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get('slot')==$1:
        print('BMC slot$1:', {k:drv.get(k) for k in ('state','led_status')})
        break"; }
cli_locate(){ ps3cli /c1 /e0 /s$1 show all | grep -iE 'locate' | head -2; }
vd_locate(){ ps3cli /c1 /v0 show all | grep -iE 'locate' | head -2; }
echo "=== ROW21 LOCATE SECTION ==="
login
printf 'L1 physical locate START on s0: [1,23,0,1]\n'
act SetPhysicalManageStartStopLocate '{"data":[1,23,0,1]}'
sleep 5; led 0; cli_locate 0
ipmitool sel elist > "$base/selL_p_start.txt"; diff "$base/sel2_hs.txt" "$base/selL_p_start.txt" | grep "^>" | head -3
printf 'L2 physical locate STOP on s0: [1,23,0,0]\n'
act SetPhysicalManageStartStopLocate '{"data":[1,23,0,0]}'
sleep 5; led 0; cli_locate 0
printf 'L3 virtual locate START on v0: [1,0,0,1]\n'
act SetVirtualManageStartStopLocate '{"data":[1,0,0,1]}'
sleep 5; vd_locate
ipmitool sel elist > "$base/selL_v_start.txt"; diff "$base/selL_p_start.txt" "$base/selL_v_start.txt" | grep "^>" | head -3
printf 'L4 virtual locate STOP on v0: [1,0,0,0]\n'
act SetVirtualManageStartStopLocate '{"data":[1,0,0,0]}'
sleep 5; vd_locate
printf 'L5 passthrough locate: s2 -> JBOD prep then locate\n'
ps3cli /c1 /e0 /s2 delete hotsparedrive | grep -E "Status" | head -1
sleep 5
act SetPhysicalDeviceState '{"data":[1,22,64]}'
sleep 8; cli 2
printf 'L6 passthrough locate START on s2: [1,22,0,1]\n'
act SetPhysicalManageStartStopLocate '{"data":[1,22,0,1]}'
sleep 5; led 2; cli_locate 2
printf 'L7 passthrough locate STOP on s2: [1,22,0,0]\n'
act SetPhysicalManageStartStopLocate '{"data":[1,22,0,0]}'
sleep 5; led 2; cli_locate 2
printf 'L8 restore s2: UGood(0) then HS\n'
act SetPhysicalDeviceState '{"data":[1,22,0]}'
sleep 6
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalManageHotSpare" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1,22,0]}' -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+' | head -1
sleep 8; cli 2
logout
echo LOCATE_SECTION_DONE
