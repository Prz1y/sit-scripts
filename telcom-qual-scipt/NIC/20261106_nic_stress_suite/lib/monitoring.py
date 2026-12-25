"""Read-only host monitoring helpers for the NIC traffic suite."""
from __future__ import print_function

import datetime
import json
import os
import shutil
import subprocess
import time
from typing import Any, Dict, List, Optional

try:
    from . import traffic
except (ImportError, ValueError):
    import traffic  # type: ignore


def _utc_now() -> str:
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")


def _run(argv: List[str], timeout: float = 10.0) -> Dict[str, Any]:
    try:
        completed = subprocess.run(
            argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            universal_newlines=True,
            timeout=timeout,
            check=False,
        )
        return {"argv": argv, "exit_code": completed.returncode, "stdout": completed.stdout, "stderr": completed.stderr}
    except FileNotFoundError:
        return {"argv": argv, "exit_code": None, "stdout": "", "stderr": "command not found: {}".format(argv[0])}
    except subprocess.TimeoutExpired as exc:
        stdout = exc.stdout.decode("utf-8", "replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        stderr = exc.stderr.decode("utf-8", "replace") if isinstance(exc.stderr, bytes) else (exc.stderr or "")
        return {"argv": argv, "exit_code": None, "stdout": stdout, "stderr": stderr, "timed_out": True}
    except OSError as exc:
        return {"argv": argv, "exit_code": None, "stdout": "", "stderr": str(exc)}


def _read_text(path: str) -> Optional[str]:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as stream:
            return stream.read()
    except OSError:
        return None






def _softnet() -> Dict[str, Any]:
    raw = _read_text("/proc/net/softnet_stat")
    if raw is None:
        return {"available": False}
    names = ["processed", "dropped", "time_squeeze", "cpu_collision", "received_rps", "flow_limit_count"]
    rows = []
    for index, line in enumerate(raw.splitlines()):
        values = []
        try:
            values = [int(value, 16) for value in line.split()]
        except ValueError:
            continue
        row = {"cpu_index": index, "raw": line}
        for column, value in enumerate(values):
            name = names[column] if column < len(names) else "field_{}".format(column)
            row[name] = value
        rows.append(row)
    return {"available": True, "rows": rows, "raw": raw}






def snapshot(req: Dict[str, Any]) -> Dict[str, Any]:
    """Collect a bounded, read-only snapshot from the local test host."""
    if not isinstance(req, dict):
        return {"ok": False, "error": "request must be a JSON object"}
    iface_value = req.get("interfaces", req.get("ifaces", req.get("iface")))
    if isinstance(iface_value, str):
        requested_ifaces = [iface_value] if iface_value else []
    elif isinstance(iface_value, list):
        requested_ifaces = [str(item) for item in iface_value]
    else:
        requested_ifaces = []

    ip_result = _run(["ip", "-j", "-s", "link"], timeout=10)
    links = []
    if ip_result["exit_code"] == 0:
        try:
            links = json.loads(ip_result["stdout"])
        except ValueError:
            links = []
    if requested_ifaces:
        links = [link for link in links if link.get("ifname") in requested_ifaces]
    ifaces = requested_ifaces or [link.get("ifname") for link in links if link.get("ifname")]

    ethtool = {}
    if shutil.which("ethtool"):
        for iface in ifaces:
            ethtool[iface] = _run(["ethtool", "-S", iface], timeout=10)

    result: Dict[str, Any] = {
        "ok": True,
        "requested_interfaces": requested_ifaces,
        "physical_interfaces": [name for name in ifaces if os.path.exists('/sys/class/net/'+name+'/device')],
        "captured_at": _utc_now(),
        "interfaces": {"command": ip_result, "links": links},
        "ethtool_stats": ethtool,
        "softnet_stat": _softnet(),
        "interrupts": {"raw": _read_text("/proc/interrupts")},
    }
    journal_begin = req.get("journal_begin")
    journal_end = req.get("journal_end")
    if journal_begin or journal_end:
        journal_cmd = ["journalctl", "-k", "-o", "short-iso"]
        def journal_timestamp(value):
            try:
                return datetime.datetime.fromisoformat(str(value)).astimezone().strftime("%Y-%m-%d %H:%M:%S")
            except ValueError:
                return str(value)
        if journal_begin:
            journal_cmd.extend(["--since", journal_timestamp(journal_begin)])
        if journal_end:
            journal_cmd.extend(["--until", journal_timestamp(journal_end)])
        result["kernel_journal"] = _run(journal_cmd, timeout=20)

    sel_phase = req.get("sel_phase")
    include_sel = req.get("include_bmc_sel", sel_phase in ("baseline", "end"))
    if include_sel:
        if shutil.which("ipmitool"):
            result["bmc_sel"] = {"phase": sel_phase or "snapshot", **_run(["ipmitool", "sel", "list"], timeout=20)}
        else:
            result["bmc_sel"] = {"phase": sel_phase or "snapshot", "exit_code": None, "stderr": "command not found: ipmitool"}
    return result


def _monitor_req(req: Dict[str, Any]) -> Dict[str, Any]:
    run_dir = req.get("run_dir") if isinstance(req, dict) else None
    token = req.get("token") if isinstance(req, dict) else None
    if not isinstance(run_dir, str) or not os.path.isabs(run_dir):
        raise ValueError("run_dir must be an absolute path")
    if not isinstance(token, str) or not token:
        raise ValueError("token must be a non-empty string")
    return {
        "run_dir": os.path.join(os.path.abspath(run_dir), "monitoring"),
        "token": token,
        "lease_seconds": float(req.get("lease_seconds", 60)),
    }


def start(req: Dict[str, Any]) -> Dict[str, Any]:
    """Start sar under run_dir/monitoring and capture the BMC/host baseline."""
    try:
        monitor = _monitor_req(req)
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}
    baseline_request = dict(req)
    baseline_request["sel_phase"] = "baseline"
    baseline = snapshot(baseline_request)
    sar = shutil.which("sar")
    if not sar:
        return {"ok": False, "error": "sar command not found", "snapshot": baseline}
    argv = [sar, "-n", "DEV", "2"]
    monitor_cpus = req.get("monitor_cpus")
    if monitor_cpus:
        taskset = shutil.which("taskset")
        if taskset:
            cpus = monitor_cpus if isinstance(monitor_cpus, str) else ",".join(str(item) for item in monitor_cpus)
            argv = [taskset, "-c", str(cpus)] + argv
    job = {
        "id": "sar_dev2",
        "argv": argv,
        "duration_seconds": float(req.get("monitor_duration_seconds", 173100)),
        "kind": "listener",
        "iface": str(req.get("iface", "")),
    }
    state = traffic.start(dict(monitor, jobs=[job]))
    return {"ok": bool(state.get("ok")), "state": state, "snapshot": baseline, "monitor_dir": monitor["run_dir"]}


def status(req: Dict[str, Any]) -> Dict[str, Any]:
    try:
        monitor = _monitor_req(req)
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}
    status_request = dict(monitor)
    status_request["refresh_lease"] = req.get("refresh_lease", True)
    state = traffic.status(status_request)
    result = {"ok": bool(state.get("ok")), "state": state, "monitor_dir": monitor["run_dir"]}
    if req.get("capture_snapshot"):
        result["snapshot"] = snapshot(req)
    return result


def stop(req: Dict[str, Any]) -> Dict[str, Any]:
    try:
        monitor = _monitor_req(req)
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}
    state = traffic.stop(monitor)
    final_request = dict(req)
    final_request["sel_phase"] = "end"
    final = snapshot(final_request)
    return {"ok": bool(state.get("ok")), "state": state, "snapshot": final, "monitor_dir": monitor["run_dir"]}
