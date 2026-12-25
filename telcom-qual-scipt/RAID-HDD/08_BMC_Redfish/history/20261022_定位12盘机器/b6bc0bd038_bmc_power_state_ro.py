# -*- coding: utf-8 -*-
"""只读：经 BMC Redfish 查询 176 的电源/系统状态（标准库 urllib，仅 GET）。"""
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

url = "https://10.8.149.6/redfish/v1/Systems/1"
req = urllib.request.Request(url, headers={"Authorization": "Basic " + token, "Accept": "application/json"})
with urllib.request.urlopen(req, timeout=25, context=ctx) as resp:
    print("HTTP", resp.status)
    obj = json.loads(resp.read().decode("utf-8"))

keep = {k: obj.get(k) for k in (
    "SerialNumber", "PowerState", "Status", "BootProgress", "IndicatorLED", "HostName", "LastResetTime")}
print(json.dumps(keep, ensure_ascii=False, indent=2))
out = Path(__file__).resolve().parent / "bmc_systems1_20261022.json"
out.write_text(json.dumps(keep, ensure_ascii=False, indent=2), encoding="utf-8")
print("saved", out)
