#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp); body=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o "$body"
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
echo "MY_SESSION=$loc"
g(){ timeout 20 curl -sk -H "X-Auth-Token: $tok" "$BMC$1"; }
g /redfish/v1/SessionService/Sessions > "$body"
python3 - "$body" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
for m in d.get('Members',[]):
    print(m['@odata.id'])
PY
for s in $(g /redfish/v1/SessionService/Sessions | python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(m["@odata.id"] for m in d.get("Members",[])))'); do
  case "$s" in "$loc") echo "KEEP $s";; *) code=$(timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" -o /dev/null -w "%{http_code}" "$BMC$s"); echo "DELETE $s -> $code";; esac
done
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
rm -f "$hdr" "$body"
echo SESSION_CLEANUP_DONE
