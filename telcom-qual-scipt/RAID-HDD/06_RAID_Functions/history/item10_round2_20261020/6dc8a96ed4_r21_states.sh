#!/bin/bash
set -u
export LC_ALL=C
BMC=https://10.8.149.206
base=/root/raid10i_row21_20261020
mkdir -p "$base"
sel(){ ipmitool sel elist > "$base/$1.txt"; diff "$base/sel_base.txt" "$base/$1.txt" 2>/dev/null | grep "^>" | tail -2; }
oob(){ local d=$1 s=$2; timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalDeviceState" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "{\"data\":[1,$d,$s]}" -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+|HTTP=[0-9]+' | tr '\n' ' '; echo; }
bmcstate(){ timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' | python3 -c '
import json,sys
d=json.load(sys.stdin); raw=d.get("data"); obj=json.loads(raw) if isinstance(raw,str) else raw
for drv in obj:
    if drv.get("slot")=='$3':
        print("BMC:", {k:drv.get(k) for k in ("dev_id","slot","state","led_status")})
        break'; }
login(){ hdr=$(mktemp); timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
  tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
  loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr"); rm -f "$hdr"; }
logout(){ [ -n "${loc:-}" ] && timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null; }
echo "=== ROW21 STATE-SETTING SECTION ==="
printf 'START_AT='; date -Is
login
ipmitool sel elist > "$base/sel_base.txt"
echo "--- 1) s1 (RAID1 member) offline(16)"
oob 24 16; sleep 12
ps3cli /c1 /e0 /s1 show all | grep -E '^\s+\|0:1 ' | head -1
bmcstate 24 1; sel st_s1_offline
echo "--- 2) s1 online(24)"
oob 24 24; sleep 12
ps3cli /c1 /e0 /s1 show all | grep -E '^\s+\|0:1 ' | head -1
bmcstate 24 1; sel st_s1_online
echo "--- 3) s2 (GHS) -> UGood(state 0)"
oob 22 0; sleep 10
ps3cli /c1 /e0 /s2 show all | grep -E '^\s+\|0:2 ' | head -1
bmcstate 22 2; sel st_s2_ugood
echo "--- 4) s2 UGood -> JBOD(state 64)"
oob 22 64; sleep 10
ps3cli /c1 /e0 /s2 show all | grep -E '^\s+\|0:2 ' | head -1
bmcstate 22 2; sel st_s2_jbod
echo "--- 5) s2 -> HS: SetPhysicalManageHotSpare [1,22,0]"
timeout 60 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/SetPhysicalManageHotSpare" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1,22,0]}' -w " HTTP=%{http_code}" | tr -d '\n' | grep -oE '"data": *[0-9-]+|HTTP=[0-9]+' | tr '\n' ' '; echo
sleep 10
ps3cli /c1 /e0 /s2 show all | grep -E '^\s+\|0:2 ' | head -1
bmcstate 22 2; sel st_s2_hs
logout
echo STATE_SECTION_DONE
