#!/usr/bin/env python3
"""Query Redfish Chassis NetworkAdapters and OEM NIC inventory."""
import argparse
import json
import os
import requests
import urllib3

urllib3.disable_warnings()


def main():
    p = argparse.ArgumentParser(description="Query Redfish NIC inventory")
    p.add_argument("--host", default=os.environ.get("BMC_IP", ""), required=not os.environ.get("BMC_IP"))
    p.add_argument("--user", default=os.environ.get("BMC_USER", "admin"))
    p.add_argument("--password", default=os.environ.get("BMC_PASS", ""), required=not os.environ.get("BMC_PASS"))
    args = p.parse_args()

    base = f"https://{args.host}"
    auth = (args.user, args.password)

    def get(uri):
        r = requests.get(base + uri, auth=auth, verify=False, timeout=15)
        if r.status_code == 200:
            return r.json()
        print(f"FAIL {uri}: {r.status_code}")
        return None

    for uri in [
        "/redfish/v1/Chassis",
        "/redfish/v1/Chassis/1/NetworkAdapters",
        "/redfish/v1/Systems/1/Oem",
    ]:
        print(f"\n=== {uri} ===")
        data = get(uri)
        if data:
            print(json.dumps(data, indent=2)[:4000])

    data = get("/redfish/v1/Chassis/1/NetworkAdapters")
    if data and "Members" in data:
        for m in data["Members"]:
            print(f"\n--- {m['@odata.id']} ---")
            nic = get(m["@odata.id"])
            if nic:
                print(json.dumps(nic, indent=2)[:3000])


if __name__ == "__main__":
    main()
