#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllLDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d '{"data":[1]}' -o /tmp/ld.json -w "HTTP=%{http_code}\n"
python3 - <<'PY'
import json
d=json.load(open('/tmp/ld.json'))
raw=d.get('data')
obj=json.loads(raw) if isinstance(raw,str) else raw
print(json.dumps(obj, ensure_ascii=False, indent=1)[:2200])
PY
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo DONE
