#!/usr/bin/env python3
"""Query Redfish NetworkPorts for all discovered NetworkAdapters."""
import argparse
import json
import os
import requests
import urllib3

urllib3.disable_warnings()


def main():
    p = argparse.ArgumentParser(description="Query Redfish NIC NetworkPorts")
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

    adapters = get("/redfish/v1/Chassis/1/NetworkAdapters")
    if not adapters or "Members" not in adapters:
        return
    for m in adapters["Members"]:
        base_uri = m["@odata.id"].rstrip("/")
        print(f"\n=== {base_uri}/NetworkPorts ===")
        ports = get(f"{base_uri}/NetworkPorts")
        if ports and "Members" in ports:
            for pm in ports["Members"]:
                print(f"\n--- {pm['@odata.id']} ---")
                port = get(pm["@odata.id"])
                if port:
                    print(json.dumps(port, indent=2)[:2000])


if __name__ == "__main__":
    main()
