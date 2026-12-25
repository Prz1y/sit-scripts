# -*- coding: utf-8 -*-
"""只读：经 BMC Redfish 核对本机存储控制器与物理盘数量（确认 10i 下挂 12 盘）。仅 GET。"""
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
BASE = "https://10.8.149.6"


def get(path):
    req = urllib.request.Request(BASE + path, headers={"Authorization": "Basic " + token, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=25, context=ctx) as resp:
        return json.loads(resp.read().decode("utf-8"))


sys1 = get("/redfish/v1/Systems/1")
assert sys1.get("SerialNumber") == "QMR805KC0006A", sys1.get("SerialNumber")
print("SYSTEM_SN", sys1["SerialNumber"], "PowerState", sys1.get("PowerState"))

coll = get(sys1["Storage"]["@odata.id"])
print("STORAGE_MEMBERS", len(coll.get("Members", [])))

rows = []
for m in coll.get("Members", []):
    sc = get(m["@odata.id"])
    drives = sc.get("Drives", [])
    vols = sc.get("Volumes")
    nvol = "?"
    if isinstance(vols, dict) and vols.get("@odata.id"):
        try:
            nvol = len(get(vols["@odata.id"]).get("Members", []))
        except Exception:  # noqa: BLE001
            nvol = "err"
    rows.append({
        "id": sc.get("Id"),
        "name": sc.get("Name"),
        "model": sc.get("Model"),
        "serial": sc.get("SerialNumber"),
        "fw": sc.get("FirmwareVersion"),
        "drives": len(drives),
        "volumes": nvol,
        "health": (sc.get("Status") or {}).get("Health"),
    })

for r in rows:
    print(json.dumps(r, ensure_ascii=False))

total = sum(r["drives"] for r in rows)
print("TOTAL_DRIVES", total)
out = Path(__file__).resolve().parent / "bmc_storage_20261022.json"
out.write_text(json.dumps({"system": {"SerialNumber": sys1["SerialNumber"], "PowerState": sys1.get("PowerState")},
                           "controllers": rows, "total_drives": total}, ensure_ascii=False, indent=2), encoding="utf-8")
print("saved", out)
