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
oob(){ timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalDeviceState" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "{\"data\":[1,$1,$2]}" -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+|HTTP=[0-9]+' | tr '\n' ' '; echo; }
bmcstate(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c "
import json,sys
d=json.load(sys.stdin); raw=d.get('data'); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get('slot')==$1:
        print('BMC:', {k:drv.get(k) for k in ('dev_id','slot','state','led_status')})
        break"; }
cli(){ ps3cli /c1 /e0 /s$1 show all | grep -E "^\s+\|0:$1 " | head -1; }
echo "=== ROW21 s2 JOURNEY (approved prep flow) ==="
login
printf 'STEP1 CLI prep: delete hotsparedrive on s2\n'
ps3cli /c1 /e0 /s2 delete hotsparedrive | grep -E "Status" | head -1
sleep 8; cli 2; bmcstate 2; ipmitool sel elist > "$base/sel2_base.txt"
printf 'STEP2 OOB: s2 -> JBOD (state 64)\n'
oob 22 64; sleep 10; cli 2; bmcstate 2
ipmitool sel elist > "$base/sel2_jbod.txt"; diff "$base/sel2_base.txt" "$base/sel2_jbod.txt" | grep "^>" | head -3
printf 'STEP3 OOB: s2 -> UGood (state 0)\n'
oob 22 0; sleep 10; cli 2; bmcstate 2
ipmitool sel elist > "$base/sel2_ugood.txt"; diff "$base/sel2_jbod.txt" "$base/sel2_ugood.txt" | grep "^>" | head -3
printf 'STEP4 OOB: s2 -> HS (SetPhysicalManageHotSpare [1,22,0])\n'
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalManageHotSpare" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1,22,0]}' -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+|HTTP=[0-9]+' | tr '\n' ' '; echo
sleep 10; cli 2; bmcstate 2
ipmitool sel elist > "$base/sel2_hs.txt"; diff "$base/sel2_ugood.txt" "$base/sel2_hs.txt" | grep "^>" | head -3
logout
echo S2_JOURNEY_DONE
