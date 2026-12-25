#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
login=$(timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr")
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
if [ -z "$tok" ]; then echo LOGIN_FAILED; exit 9; fi
g(){ timeout 20 curl -sk -H "X-Auth-Token: $tok" "$BMC$1"; }
case "${1:-tree}" in
  tree)
    echo '--- /redfish/v1/Systems'; g /redfish/v1/Systems | head -c 600; echo
    echo '--- System1 Storage links'; g /redfish/v1/Systems/1 | python3 -c 'import json,sys; d=json.load(sysstdin:=sys.stdin)' 2>/dev/null || g /redfish/v1/Systems/1 | tr ',' '\n' | grep -iE 'storage|processor|memory' | head -20
    echo '--- /redfish/v1/Systems/1/Storage'; g /redfish/v1/Systems/1/Storage | tr ',' '\n' | grep -E '"@odata.id"|Members' | head -20
    ;;
  storage)
    echo '--- Storage collection'; g /redfish/v1/Systems/1/Storage | head -c 1200; echo
    for m in $(g /redfish/v1/Systems/1/Storage | tr ',' '\n' | grep -oE '/redfish/v1/Systems/1/Storage/[A-Za-z0-9_-]+' | sort -u); do
      echo "--- $m"
      g "$m" | tr ',' '\n' | grep -iE '"State"|"Health"|"Name"|Model|Firmware' | head -12
      echo "--- $m/Drives"
      g "$m/Drives" | tr ',' '\n' | grep -oE '/redfish/v1/.*/Drives/[A-Za-z0-9_-]+' | sort -u | head -12
    done
    ;;
  drives)
    coll=${2:-/redfish/v1/Systems/1/Storage/0/Drives}
    for d in $(g "$coll" | tr ',' '\n' | grep -oE "$coll/[A-Za-z0-9_-]+" | sort -u); do
      echo "--- $d"
      g "$d" | tr ',' '\n' | grep -iE '"Name"|Model|SerialNumber|"State"|"Health"|PHYSlot|Location' | head -10
    done
    ;;
esac
if [ -n "$loc" ]; then timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null; fi
echo RF_DONE
