#!/bin/bash
set -u
BMC=https://10.8.149.206
hdr=$(mktemp)
timeout 20 curl -sk -X POST $BMC/redfish/v1/SessionService/Sessions -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -D "$hdr" -o /dev/null
tok=$(awk 'BEGIN{IGNORECASE=1}/^X-Auth-Token:/{gsub("\r","");print $2}' "$hdr")
loc=$(awk 'BEGIN{IGNORECASE=1}/^Location:/{gsub("\r","");print $2}' "$hdr")
rm -f "$hdr"
timeout 30 curl -sk -X POST "$BMC/com/oembmc/controller/raid/entry/action/RAIDAllHDDInfo" \
  -H "X-Auth-Token: $tok" -H 'Content-Type: application/json' \
  -d '{"data":[21527]}' -o /tmp/hdd.json -w "HTTP=%{http_code}\n"
python3 - <<'PY'
import json
d=json.load(open('/tmp/hdd.json'))
data=d.get('data')
s=json.dumps(data)
print('DATA_TYPE=',type(data).__name__,'LEN=',len(s))
obj=json.loads(s) if isinstance(data,str) else data
def walk(o,path=""):
    if isinstance(o,list):
        for i,v in enumerate(o[:12]): walk(v,path+f"[{i}]")
    elif isinstance(o,dict):
        if 'dev_id' in o or 'slot' in o:
            print(path, {k:o[k] for k in o if k in ('dev_id','slot','state','serial','SN','Slot','dev_type')})
        else:
            for k,v in list(o.items())[:20]: walk(v,path+"."+k)
walk(obj)
PY
timeout 10 curl -sk -X DELETE -H "X-Auth-Token: $tok" "$BMC$loc" >/dev/null
echo DONE
