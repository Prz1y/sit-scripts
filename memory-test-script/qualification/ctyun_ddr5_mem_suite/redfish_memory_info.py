#!/usr/bin/env python3
"""
Redfish Memory Information Retrieval Script

Usage:
    python redfish_memory_info.py --host <BMC_IP> --user <USERNAME> --password <PASSWORD>
    python redfish_memory_info.py --host 192.168.1.100 --user admin --password '<your_password>'

Description:
    Retrieves memory (DIMM) information from a server BMC via Redfish API.
    Supports both Session-based and Basic authentication.
    Prints the Redfish URI used, GET response details, and a test case table.
"""

import argparse
import json
import os
import sys
from datetime import datetime

import urllib3
import requests

urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

MEMORY_URIS = [
    "/redfish/v1/Systems/1/MemoryView",
    "/redfish/v1/Systems/1/Memory",
]

SESSION_PATHS = [
    "/redfish/v1/SessionService/Sessions",
    "/redfish/v1/Sessions",
]

TEST_CASES = [
    ("a", "Memory Name",         "Name",              "Name"),
    ("b", "Logical Number",      "ID",                "ID"),
    ("c", "Serial Number",       "Serial Number",     "Serial Number"),
    ("d", "Memory Device Type",  "MemoryDeviceType",  "Memory Device Type"),
    ("e", "Manufacturer",        "Manufacturer",      "Manufacturer"),
    ("f", "Model",               "Model",             "Model"),
    ("g", "Associated CPU",      "AssociatedProcess", "AssociatedProcess"),
    ("h", "Capacity",            "CapacityMiB",       "Capacity MiB"),
    ("i", "Base Module Type",    "BaseModuleType",    "Base Module Type"),
    ("j", "Health Status",       "Status.Health",     "Status: Health"),
    ("k", "Operating Speed",     "OperatingSpeedMhz", "Operating Speed MHz"),
]


def build_url(host, uri):
    return "https://{host}{uri}".format(host=host, uri=uri)


def create_redfish_session(host, username, password, timeout):
    sess = requests.Session()
    sess.verify = False

    for session_path in SESSION_PATHS:
        login_url = build_url(host, session_path)
        print("  [Auth] Trying session login: POST {url}".format(url=login_url))
        try:
            resp = sess.post(
                login_url,
                json={"UserName": username, "Password": password},
                timeout=timeout,
            )
        except requests.exceptions.RequestException as e:
            print("         Connection error: {err}".format(err=e))
            continue

        if resp.status_code in (200, 201, 204):
            token = resp.headers.get("X-Auth-Token", "")
            print("         Session created successfully (HTTP {code})".format(code=resp.status_code))
            if token:
                sess.headers.update({"X-Auth-Token": token})
            return sess, "session"

        print("         HTTP {code}".format(code=resp.status_code))
        if resp.status_code == 401:
            try:
                err_data = resp.json()
                msg = err_data.get("error", {}).get("@Message.ExtendedInfo", [{}])[0].get("Message", "")
                if msg:
                    print("         {msg}".format(msg=msg))
            except Exception:
                pass

    return None, None


def redfish_get_with_auth(url, sess, username, password, auth_mode, timeout):
    print("  [HTTP] GET {url}".format(url=url))
    try:
        if auth_mode == "session" and sess:
            resp = sess.get(url, timeout=timeout)
        else:
            resp = requests.get(url, auth=(username, password), verify=False, timeout=timeout)
    except requests.exceptions.RequestException as e:
        print("         Connection error: {err}".format(err=e))
        return None, 0

    print("         Status: {code}".format(code=resp.status_code))

    if resp.status_code != 200:
        if resp.status_code == 401:
            print("         Authentication failed. Check username and password.")
        return None, resp.status_code

    try:
        return resp.json(), resp.status_code
    except json.JSONDecodeError:
        print("         Failed to parse JSON response.")
        return None, resp.status_code


def discover_memory_endpoint(host, sess, username, password, auth_mode, timeout):
    print("")
    print("=" * 120)
    print("  [Step 1] Discover Memory Endpoint")
    print("=" * 120)

    for mem_uri in MEMORY_URIS:
        url = build_url(host, mem_uri)
        print("  Trying: {url}".format(url=url))
        data, _status = redfish_get_with_auth(url, sess, username, password, auth_mode, timeout)
        if data is not None:
            print("  [OK] Endpoint found: {uri}".format(uri=mem_uri))
            return mem_uri, data

    print("")
    print("[ERROR] Could not access any memory endpoint. Tried:")
    for mem_uri in MEMORY_URIS:
        print("         {uri}".format(uri=mem_uri))
    print("[ERROR] Please verify:")
    print("         - BMC username/password are correct (admin privileges)")
    print("         - BMC Redfish service is running")
    print("         - The system ID (e.g., '1') is correct")
    sys.exit(1)


def parse_memory_members(data, host, sess, username, password, auth_mode, timeout):
    members = data.get("Members", [])
    print("")
    print("=" * 120)
    print("  [Step 3] Memory Members Overview")
    print("=" * 120)
    print("  Total memory device count: {count}".format(count=len(members)))
    print("")

    if len(members) == 0:
        print("[WARN] No memory members found in the response.")
        return []

    memory_list = []

    for idx, member in enumerate(members):
        odata_id = member.get("@odata.id", "")
        if not odata_id:
            print("[WARN] Member #{num}: missing @odata.id, skipping.".format(num=idx + 1))
            continue

        member_url = build_url(host, odata_id)

        print("-" * 120)
        print("  [{num}/{total}] Fetching detail: {url}".format(num=idx + 1, total=len(members), url=member_url))

        member_data, http_status = redfish_get_with_auth(member_url, sess, username, password, auth_mode, timeout)
        if member_data:
            info = extract_memory_info(member_data, odata_id, member_url, http_status)
            memory_list.append(info)
            print_memory_info(info)
        else:
            print("[WARN] Failed to fetch member #{num}".format(num=idx + 1))

    return memory_list


def extract_memory_info(data, odata_id, member_url, http_status):
    info = {}

    info["Redfish URI"] = odata_id
    info["Redfish Full URL"] = member_url
    info["HTTP Status"] = str(http_status)
    info["Name"] = safe_get(data, "Name")
    info["ID"] = safe_get(data, "Id")

    info["Serial Number"] = safe_get(data, "SerialNumber")
    info["Memory Device Type"] = safe_get(data, "MemoryDeviceType")
    info["Manufacturer"] = safe_get(data, "Manufacturer")
    model = safe_get(data, "Model")
    if model == "N/A":
        model = safe_get(data, "PartNumber")
    info["Model"] = model
    associated = safe_get(data, "AssociatedProcess")
    if associated == "N/A":
        mem_loc = data.get("MemoryLocation", {})
        socket = mem_loc.get("Socket")
        if socket is not None:
            associated = "CPU{num}".format(num=socket)
    info["AssociatedProcess"] = associated

    info["Capacity MiB"] = safe_get(data, "CapacityMiB")
    info["Base Module Type"] = safe_get(data, "BaseModuleType")

    status = data.get("Status", {})
    info["Status: Health"] = safe_get(status, "Health")
    info["Status: State"] = safe_get(status, "State")

    info["Operating Speed MHz"] = safe_get(data, "OperatingSpeedMhz")

    return info


def safe_get(data, key):
    value = data.get(key)
    if value is None or value == "":
        return "N/A"
    if isinstance(value, list):
        return ", ".join(str(v) for v in value)
    return value


def print_memory_info(info):
    print("")
    print("  --- Memory Module Detail ---")
    print("  Redfish URI               : {val}".format(val=info.get("Redfish URI", "N/A")))
    print("  Name                      : {val}".format(val=info.get("Name", "N/A")))
    print("  ID (Logical Number)       : {val}".format(val=info.get("ID", "N/A")))
    print("  Serial Number             : {val}".format(val=info.get("Serial Number", "N/A")))
    print("  Memory Device Type        : {val}".format(val=info.get("Memory Device Type", "N/A")))
    print("  Manufacturer              : {val}".format(val=info.get("Manufacturer", "N/A")))
    print("  Model                     : {val}".format(val=info.get("Model", "N/A")))
    print("  Associated Process        : {val}".format(val=info.get("AssociatedProcess", "N/A")))
    print("  Capacity MiB              : {val}".format(val=info.get("Capacity MiB", "N/A")))
    print("  Base Module Type          : {val}".format(val=info.get("Base Module Type", "N/A")))
    print("  Status: Health            : {val}".format(val=info.get("Status: Health", "N/A")))
    print("  Status: State             : {val}".format(val=info.get("Status: State", "N/A")))
    print("  Operating Speed MHz       : {val}".format(val=info.get("Operating Speed MHz", "N/A")))


def print_test_case_table(host, memory_uri, memory_list):
    print("")
    print("=" * 120)
    print("  [Step 4] Test Case Result Table")
    print("=" * 120)
    print("")
    print("  Test Case: Redfish Memory Information Retrieval")
    print("  BMC IP   : {host}".format(host=host))
    print("  Redfish URI: https://{host}{uri}".format(host=host, uri=memory_uri))
    print("  Total DIMM Count: {count}".format(count=len(memory_list)))
    print("")

    if not memory_list:
        print("  [RESULT] FAIL - No memory data retrieved.")
        print("=" * 120)
        return

    COL_WIDTHS = {
        "No.": 4,
        "TestCase": 20,
        "Keyword": 18,
        "RedfishField": 22,
        "DIMM1": 28,
    }
    if len(memory_list) >= 2:
        COL_WIDTHS["DIMM2"] = 28
    if len(memory_list) >= 3:
        COL_WIDTHS["DIMM3"] = 28

    dimm_cols = []
    for i in range(len(memory_list)):
        col_name = "DIMM{num}".format(num=i + 1)
        dimm_cols.append(col_name)
        if col_name not in COL_WIDTHS:
            COL_WIDTHS[col_name] = 28

    header = "  | {no} | {tc} | {kw} | {rf} |".format(
        no="No.".center(COL_WIDTHS["No."]),
        tc="TestCase".center(COL_WIDTHS["TestCase"]),
        kw="Keyword".center(COL_WIDTHS["Keyword"]),
        rf="RedfishField".center(COL_WIDTHS["RedfishField"]),
    )
    for i, dc in enumerate(dimm_cols):
        header += " {dimm} |".format(dimm="DIMM{num}".format(num=i + 1).center(COL_WIDTHS[dc]))
    print(header)

    sep = "  |-{no}-|-{tc}-|-{kw}-|-{rf}-|".format(
        no="-" * COL_WIDTHS["No."],
        tc="-" * COL_WIDTHS["TestCase"],
        kw="-" * COL_WIDTHS["Keyword"],
        rf="-" * COL_WIDTHS["RedfishField"],
    )
    for i, dc in enumerate(dimm_cols):
        sep += "-{dimm}-|".format(dimm="-" * COL_WIDTHS[dc])
    print(sep)

    for tc_letter, tc_name, rf_field, info_key in TEST_CASES:
        row = "  | {no} | {tc} | {kw} | {rf} |".format(
            no=tc_letter.center(COL_WIDTHS["No."]),
            tc=tc_name.ljust(COL_WIDTHS["TestCase"]),
            kw=rf_field.ljust(COL_WIDTHS["Keyword"]),
            rf=info_key.ljust(COL_WIDTHS["RedfishField"]),
        )
        for i, dc in enumerate(dimm_cols):
            if i < len(memory_list):
                val = str(memory_list[i].get(info_key, "N/A"))
                if len(val) > COL_WIDTHS[dc]:
                    val = val[:COL_WIDTHS[dc] - 3] + "..."
                row += " {val} |".format(val=val.ljust(COL_WIDTHS[dc]))
            else:
                row += " {val} |".format(val="N/A".ljust(COL_WIDTHS[dc]))
        print(row)

    uri_row = "  | {no} | {tc} | {kw} | {rf} |".format(
        no="-".center(COL_WIDTHS["No."]),
        tc="Redfish URI".ljust(COL_WIDTHS["TestCase"]),
        kw="Redfish URI".ljust(COL_WIDTHS["Keyword"]),
        rf="Redfish URI".ljust(COL_WIDTHS["RedfishField"]),
    )
    for i, dc in enumerate(dimm_cols):
        val = str(memory_list[i].get("Redfish URI", "N/A")) if i < len(memory_list) else "N/A"
        if len(val) > COL_WIDTHS[dc]:
            val = val[:COL_WIDTHS[dc] - 3] + "..."
        uri_row += " {val} |".format(val=val.ljust(COL_WIDTHS[dc]))
    print(uri_row)

    status_row = "  | {no} | {tc} | {kw} | {rf} |".format(
        no="-".center(COL_WIDTHS["No."]),
        tc="HTTP Status".ljust(COL_WIDTHS["TestCase"]),
        kw="HTTP Status".ljust(COL_WIDTHS["Keyword"]),
        rf="HTTP Status".ljust(COL_WIDTHS["RedfishField"]),
    )
    for i, dc in enumerate(dimm_cols):
        val = str(memory_list[i].get("HTTP Status", "N/A")) if i < len(memory_list) else "N/A"
        status_row += " {val} |".format(val=val.ljust(COL_WIDTHS[dc]))
    print(status_row)

    print("")

    all_healthy = all(
        str(info.get("Status: Health", "")).upper() in ("OK", "N/A")
        for info in memory_list
    )
    if memory_list and all_healthy:
        print("  [RESULT] PASS - All {count} memory modules report healthy status.".format(count=len(memory_list)))
    elif memory_list:
        unhealthy = [
            info.get("Name", "Unknown")
            for info in memory_list
            if str(info.get("Status: Health", "")).upper() not in ("OK", "N/A")
        ]
        print("  [RESULT] FAIL - Modules with issues: {modules}".format(modules=", ".join(unhealthy)))
    else:
        print("  [RESULT] FAIL - No memory module data retrieved.")

    print("=" * 120)


def logout_session(host, sess, timeout):
    if not sess:
        return
    for session_path in SESSION_PATHS:
        try:
            logout_url = build_url(host, session_path)
            sess.delete(logout_url, timeout=timeout)
            print("  [Auth] Session logged out.")
            return
        except Exception:
            pass


def save_results(output_dir, host, memory_uri, raw_data, memory_list):
    os.makedirs(output_dir, exist_ok=True)

    raw_json_path = os.path.join(output_dir, "redfish_memory_raw.json")
    with open(raw_json_path, "w", encoding="utf-8") as f:
        json.dump(raw_data, f, indent=2, ensure_ascii=False)
    print("  [SAVE] Raw JSON response -> {path}".format(path=raw_json_path))

    result_json_path = os.path.join(output_dir, "redfish_memory_result.json")
    result_data = {
        "host": host,
        "redfish_uri": "https://{host}{uri}".format(host=host, uri=memory_uri),
        "timestamp": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "total_dimm_count": len(memory_list),
        "memory_modules": memory_list,
    }
    with open(result_json_path, "w", encoding="utf-8") as f:
        json.dump(result_data, f, indent=2, ensure_ascii=False)
    print("  [SAVE] Parsed result JSON -> {path}".format(path=result_json_path))

    csv_path = os.path.join(output_dir, "redfish_memory_result.csv")
    csv_tmp = csv_path + ".tmp"
    try:
        os.remove(csv_tmp)
    except OSError:
        pass
    with open(csv_tmp, "w", encoding="utf-8-sig") as f:
        headers = [
            "No.", "TestCase", "RedfishField",
        ] + ["DIMM{num}".format(num=i + 1) for i in range(len(memory_list))]
        f.write(",".join(headers) + "\n")

        for tc_letter, tc_name, _rf_field, info_key in TEST_CASES:
            row = [tc_letter, tc_name, info_key]
            for info in memory_list:
                val = str(info.get(info_key, "N/A"))
                row.append(val)
            f.write(",".join(row) + "\n")

        uri_row = ["-", "Redfish URI (path)", "Redfish URI"]
        for info in memory_list:
            uri_row.append(str(info.get("Redfish URI", "N/A")))
        f.write(",".join(uri_row) + "\n")

        http_row = ["-", "HTTP Status", "HTTP Status"]
        for info in memory_list:
            http_row.append(str(info.get("HTTP Status", "N/A")))
        f.write(",".join(http_row) + "\n")

        all_healthy = all(
            str(info.get("Status: Health", "")).upper() in ("OK", "N/A")
            for info in memory_list
        )
        result_status = "PASS" if (memory_list and all_healthy) else "FAIL"
        f.write("RESULT,{status},Total DIMM: {count}".format(
            status=result_status, count=len(memory_list)
        ) + "," * (len(memory_list) + 1) + "\n")

    try:
        os.replace(csv_tmp, csv_path)
    except OSError:
        pass
    print("  [SAVE] CSV table -> {path}".format(path=csv_path))

    txt_path = os.path.join(output_dir, "redfish_memory_summary.txt")
    with open(txt_path, "w", encoding="utf-8") as f:
        f.write("=" * 80 + "\n")
        f.write("Redfish Memory Information Retrieval Result\n")
        f.write("=" * 80 + "\n")
        f.write("  BMC IP       : {host}\n".format(host=host))
        f.write("  Redfish URI  : https://{host}{uri}\n".format(host=host, uri=memory_uri))
        f.write("  Timestamp    : {ts}\n".format(ts=datetime.now().strftime("%Y-%m-%d %H:%M:%S")))
        f.write("  DIMM Count   : {count}\n".format(count=len(memory_list)))
        f.write("\n")
        for idx, info in enumerate(memory_list):
            f.write("--- DIMM {num} ({name}) ---\n".format(num=idx + 1, name=info.get("Name", "N/A")))
            f.write("  Redfish URI     : {val}\n".format(val=info.get("Redfish URI", "N/A")))
            f.write("  HTTP Status     : {val}\n".format(val=info.get("HTTP Status", "N/A")))
            f.write("  Name             : {val}\n".format(val=info.get("Name", "N/A")))
            f.write("  ID               : {val}\n".format(val=info.get("ID", "N/A")))
            f.write("  Serial Number    : {val}\n".format(val=info.get("Serial Number", "N/A")))
            f.write("  Memory Type      : {val}\n".format(val=info.get("Memory Device Type", "N/A")))
            f.write("  Manufacturer     : {val}\n".format(val=info.get("Manufacturer", "N/A")))
            f.write("  Model            : {val}\n".format(val=info.get("Model", "N/A")))
            f.write("  Capacity MiB     : {val}\n".format(val=info.get("Capacity MiB", "N/A")))
            f.write("  Base Module Type : {val}\n".format(val=info.get("Base Module Type", "N/A")))
            f.write("  Status: Health   : {val}\n".format(val=info.get("Status: Health", "N/A")))
            f.write("  Status: State    : {val}\n".format(val=info.get("Status: State", "N/A")))
            f.write("  Speed MHz        : {val}\n".format(val=info.get("Operating Speed MHz", "N/A")))
            f.write("\n")
        all_healthy = all(
            str(info.get("Status: Health", "")).upper() in ("OK", "N/A")
            for info in memory_list
        )
        if memory_list and all_healthy:
            f.write("[RESULT] PASS - All {count} modules healthy.\n".format(count=len(memory_list)))
        else:
            f.write("[RESULT] FAIL\n")
    print("  [SAVE] Text summary -> {path}".format(path=txt_path))


def main():
    parser = argparse.ArgumentParser(
        description="Redfish Memory Information Retrieval Tool"
    )
    parser.add_argument(
        "--host", "-H",
        required=True,
        help="BMC IP address (e.g., 192.168.1.100)"
    )
    parser.add_argument(
        "--user", "-u",
        required=True,
        help="BMC username (admin privilege required)"
    )
    parser.add_argument(
        "--password", "-p",
        required=True,
        help="BMC password"
    )
    parser.add_argument(
        "--timeout", "-t",
        type=int,
        default=30,
        help="HTTP request timeout in seconds (default: 30)"
    )
    parser.add_argument(
        "--output-dir", "-o",
        default=None,
        help="Output directory for result files (default: ./redfish_logs/<YYYYMMDD_HHMMSS>/)"
    )

    args = parser.parse_args()
    host = args.host
    username = args.user
    password = args.password
    timeout = args.timeout
    output_dir = args.output_dir

    if output_dir is None:
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        script_dir = os.path.dirname(os.path.abspath(__file__))
        output_dir = os.path.join(script_dir, "redfish_logs", timestamp)

    print("")
    print("=" * 120)
    print("  Redfish Memory Information Retrieval Tool")
    print("=" * 120)
    print("  BMC Host      : {host}".format(host=host))
    print("  BMC Username  : {user}".format(user=username))
    print("  Timeout       : {t}s".format(t=timeout))
    print("  Output Dir    : {d}".format(d=output_dir))
    print("")

    sess, auth_mode = create_redfish_session(host, username, password, timeout)
    if sess is None:
        print("  [Auth] Session login failed. Falling back to Basic Auth.")
        auth_mode = "basic"

    memory_uri, data = discover_memory_endpoint(host, sess, username, password, auth_mode, timeout)

    print("")
    print("  --- [Step 2] Raw JSON Response (pretty-printed) ---")
    print(json.dumps(data, indent=2, ensure_ascii=False))
    print("-" * 120)

    memory_list = parse_memory_members(data, host, sess, username, password, auth_mode, timeout)
    print_test_case_table(host, memory_uri, memory_list)

    print("")
    print("=" * 120)
    print("  [Step 5] Save Result Files")
    print("=" * 120)
    save_results(output_dir, host, memory_uri, data, memory_list)

    logout_session(host, sess, timeout)


if __name__ == "__main__":
    main()
