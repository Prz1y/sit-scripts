#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
for IDX in 0 1; do
  timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
    -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' -d "{\"data\":[$IDX]}" -o /tmp/hdd$IDX.json -w "IDX=$IDX HTTP=%{http_code}\n"
done
python3 - <<'PY'
import json
for idx in (0,1):
    try:
        d=json.load(open(f'/tmp/hdd{idx}.json'))
        raw=d.get('data')
        obj=json.loads(raw) if isinstance(raw,str) else raw
        s=json.dumps(obj)
        print(f'=== IDX {idx}: type={type(obj).__name__} dev_ids found:')
        import re
        print(sorted(set(int(m) for m in re.findall(r'"dev_id":\s*(\d+)', s))))
        print('sample keys:', list(obj[0].keys()) if isinstance(obj,list) and obj else (list(obj.keys())[:15] if isinstance(obj,dict) else '?'))
    except Exception as e:
        print(f'IDX {idx} parse fail: {e}')
PY
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo DONE
