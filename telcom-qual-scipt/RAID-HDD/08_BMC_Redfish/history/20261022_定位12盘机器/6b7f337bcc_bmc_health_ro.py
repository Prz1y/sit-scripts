# -*- coding: utf-8 -*-
"""只读：查 BMC 上 176 的健康告警来源（电源/风扇/温度/最近 SEL）。仅 GET。"""
import base64
import json
import re
import ssl
import urllib.request
from pathlib import Path

LAUNCH = Path(r"D:/working2/9月/zcode work space/ipmi_poweron_176_launch.sh")
pw = re.search(r' -P (\S+)', LAUNCH.read_text(encoding="utf-8", errors="replace")).group(1).strip('\'"')
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE
token = base64.b64encode(("yfadmin:" + pw).encode()).decode()


def get(path):
    url = "https://10.8.149.6" + path
    req = urllib.request.Request(url, headers={"Authorization": "Basic " + token, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=25, context=ctx) as resp:
        return json.loads(resp.read().decode("utf-8"))


def health(o):
    st = o.get("Status") or {}
    return f"{o.get('MemberId') or o.get('Name')}: {st.get('Health')}/{st.get('State')}"


print("=== Power ===")
try:
    p = get("/redfish/v1/Chassis/1/Power")
    print("chassis:", (p.get("PowerControl") or [{}])[0].get("PowerConsumedWatts"))
    for ps in p.get("PowerSupplies", []):
        print(" PSU", ps.get("MemberId"), ps.get("Model"), ps.get("PowerOutputWatts"), health(ps))
except Exception as exc:  # noqa: BLE001
    print(" Power error:", exc)

print("=== Thermal ===")
try:
    t = get("/redfish/v1/Chassis/1/Thermal")
    for f in t.get("Fans", []):
        print(" FAN", f.get("MemberId"), f.get("Reading"), f.get("ReadingUnits"), f.get("Status", {}).get("Health"))
    for s in t.get("Temperatures", []):
        if (s.get("Status") or {}).get("Health") not in (None, "OK"):
            print(" TEMP!", s.get("MemberId"), s.get("Name"), s.get("ReadingCelsius"), s.get("Status"))
except Exception as exc:  # noqa: BLE001
    print(" Thermal error:", exc)

print("=== SEL last 8 ===")
try:
    e = get("/redfish/v1/Systems/1/LogServices/Sel/Entries?$top=8")
    for m in e.get("Members", []):
        print(" ", m.get("Created"), "|", m.get("Severity"), "|", (m.get("Message") or m.get("Name") or "")[:160])
except Exception as exc:  # noqa: BLE001
    print(" SEL error:", exc)

print("=== Processors/Memory health ===")
for sub in ("Processors", "Memory"):
    try:
        coll = get(f"/redfish/v1/Systems/1/{sub}")
        for m in coll.get("Members", []):
            o = get(m["@odata.id"])
            print(f"  {sub}:", health(o))
    except Exception as exc:  # noqa: BLE001
        print(f"  {sub} error:", exc)
