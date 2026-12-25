"""Safe CPU and optional NIC IRQ affinity checks for the NIC stress suite.

The default path validates a proposed layout and runs a real child-process
``numactl`` probe.  It never changes a process affinity.  IRQ writes require
``tune.irq: true`` and are limited to identifiable network data-queue IRQs.
"""

from __future__ import print_function

import glob
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
from typing import Any, Dict, Iterable, List, Optional, Set, Tuple

try:
    from .inventory import parse_cpu_list, read_storage_processes
except (ImportError, ValueError):  # support direct import when lib/ is on sys.path
    from inventory import parse_cpu_list, read_storage_processes


def _get(value: Any, key: str, default: Any = None) -> Any:
    if isinstance(value, dict):
        return value.get(key, default)
    return getattr(value, key, default)


def _parse_cpu_set(value: Any, field: str) -> Set[int]:
    if isinstance(value, bool):
        raise ValueError("{} must be a CPU list or CPU-list string".format(field))
    if isinstance(value, int):
        values = [value]
    elif isinstance(value, str):
        if not value.strip():
            raise ValueError("{} must not be empty".format(field))
        parsed = set()
        for part in value.split(","):
            match = re.fullmatch(r"\s*(\d+)(?:\s*-\s*(\d+))?\s*", part)
            if match is None:
                raise ValueError("{} is not a valid Linux CPU list".format(field))
            first = int(match.group(1))
            last = int(match.group(2) or first)
            if last < first:
                raise ValueError("{} contains a reversed CPU range".format(field))
            current = set(range(first, last + 1))
            if parsed & current:
                raise ValueError("{} contains duplicate CPU IDs".format(field))
            parsed.update(current)
        return parsed
    elif isinstance(value, (list, tuple, set, frozenset)):
        values = list(value)
    else:
        raise ValueError("{} must be a CPU list or CPU-list string".format(field))
    result = set()
    for cpu in values:
        if isinstance(cpu, bool) or not isinstance(cpu, int) or cpu < 0:
            raise ValueError("{} contains an invalid CPU number".format(field))
        if cpu in result:
            raise ValueError("{} contains duplicate CPU {}".format(field, cpu))
        result.add(cpu)
    if not result:
        raise ValueError("{} must not be empty".format(field))
    return result


def parse_cpu_set(value: Any, field: str = "cpus") -> Set[int]:
    """Public strict parser for integer lists and Linux CPU-list strings."""
    return _parse_cpu_set(value, field)


def format_cpu_list(cpus: Iterable[int]) -> str:
    """Format CPU IDs as a compact Linux CPU-list string."""
    values = sorted(set(cpus))
    if not values:
        return ""
    groups = []
    first = last = values[0]
    for value in values[1:]:
        if value == last + 1:
            last = value
            continue
        groups.append(str(first) if first == last else "{}-{}".format(first, last))
        first = last = value
    groups.append(str(first) if first == last else "{}-{}".format(first, last))
    return ",".join(groups)


def _read(path: str) -> Optional[str]:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read().strip()
    except (IOError, OSError):
        return None


def _read_cpu_set(path: str) -> Set[int]:
    return parse_cpu_list(_read(path) or "")


def _online_cpu_set() -> Set[int]:
    return _read_cpu_set("/sys/devices/system/cpu/online")


def _allowed_cpu_set() -> Set[int]:
    get_affinity = getattr(os, "sched_getaffinity", None)
    if get_affinity is not None:
        try:
            return set(get_affinity(0))
        except (OSError, AttributeError):
            pass
    status = _read("/proc/self/status") or ""
    for line in status.splitlines():
        if line.startswith("Cpus_allowed_list:"):
            return parse_cpu_list(line.split(":", 1)[1].strip())
    return set()


def _memory_nodes() -> Tuple[Set[int], Set[int]]:
    online = _read_cpu_set("/sys/devices/system/node/online")
    allowed = set()
    status = _read("/proc/self/status") or ""
    for line in status.splitlines():
        if line.startswith("Mems_allowed_list:"):
            allowed = parse_cpu_list(line.split(":", 1)[1].strip())
            break
    if not allowed:
        allowed = set(online)
    return online, allowed


def _sibling_map(online: Set[int]) -> Dict[int, Set[int]]:
    result = {}
    for cpu in online:
        sibling_file = "/sys/devices/system/cpu/cpu{}/topology/thread_siblings_list".format(cpu)
        siblings = _read_cpu_set(sibling_file) & online
        result[cpu] = siblings or {cpu}
    return result


def _expand_siblings(cpus: Set[int], sibling_map: Dict[int, Set[int]]) -> Set[int]:
    expanded = set()
    for cpu in cpus:
        expanded.update(sibling_map.get(cpu, {cpu}))
    return expanded


def _sibling_conflicts(left: Set[int], right: Set[int], sibling_map: Dict[int, Set[int]]) -> List[Tuple[int, int]]:
    conflicts = []
    right_expanded = _expand_siblings(right, sibling_map)
    for cpu in sorted(left):
        for sibling in sorted(sibling_map.get(cpu, {cpu}) & right_expanded):
            conflicts.append((cpu, sibling))
    return conflicts


def _validate_sets(
    bindings: Dict[str, Dict[str, Any]],
    online: Set[int],
    allowed: Set[int],
    sibling_map: Dict[int, Set[int]],
    protected: Set[int],
) -> List[str]:
    errors = []
    app_sets = []
    irq_sets = []
    protected_expanded = _expand_siblings(protected, sibling_map)
    for iface, binding in bindings.items():
        app = binding["app_set"]
        irq = binding.get("irq_set") or set()
        for label, cpus in (("app_cpus", app), ("irq_cpus", irq)):
            missing_online = sorted(cpus - online)
            missing_allowed = sorted(cpus - allowed)
            if missing_online:
                errors.append("{} {} includes offline CPU(s) {}".format(iface, label, missing_online))
            if missing_allowed:
                errors.append("{} {} includes CPU(s) outside the current allowed cpuset {}".format(iface, label, missing_allowed))
            protected_overlap = sorted(_expand_siblings(cpus, sibling_map) & protected_expanded)
            if protected and protected_overlap:
                errors.append("{} {} overlaps protected CPU core(s) via sibling(s) {}".format(iface, label, protected_overlap))
        app_sets.append((iface, app))
        if irq:
            irq_sets.append((iface, irq))
    all_app = set().union(*[item[1] for item in app_sets]) if app_sets else set()
    all_irq = set().union(*[item[1] for item in irq_sets]) if irq_sets else set()
    for app_cpu, irq_cpu in _sibling_conflicts(all_app, all_irq, sibling_map):
        errors.append("app CPU {} conflicts with IRQ CPU {} on the same SMT core".format(app_cpu, irq_cpu))
    return sorted(set(errors))


def suggest_node_local_cpus(
    node: int,
    cpu_topology: List[Dict[str, Any]],
    protected_cpus: Any,
    count: int = 1,
) -> List[int]:
    """Suggest one thread from each available local core, skipping protected cores."""
    if isinstance(count, bool) or not isinstance(count, int) or count < 1:
        raise ValueError("count must be a positive integer")
    protected = _parse_cpu_set(protected_cpus, "protected_cpus") if protected_cpus else set()
    protected_siblings = set(protected)
    core_candidates = {}
    for row in cpu_topology:
        try:
            cpu = int(row["cpu"])
        except (KeyError, TypeError, ValueError):
            continue
        if row.get("node") != node or not row.get("online", True) or not row.get("allowed", True):
            continue
        siblings_value = row.get("siblings") or [cpu]
        siblings = set(siblings_value)
        if siblings & protected_siblings:
            continue
        key = (row.get("package"), row.get("core"), tuple(sorted(siblings)))
        core_candidates.setdefault(key, set()).add(cpu)
    candidates = []
    for key in sorted(core_candidates, key=lambda entry: (entry[0] is None, entry[0] or 0, entry[1] is None, entry[1] or 0, entry[2])):
        candidates.append(min(core_candidates[key]))
    return candidates[:count]


def _parse_bindings(raw_bindings: Any) -> Dict[str, Dict[str, Any]]:
    if not isinstance(raw_bindings, dict) or not raw_bindings:
        raise ValueError("bindings must be a non-empty interface mapping")
    result = {}
    for iface, raw in raw_bindings.items():
        if not isinstance(iface, str) or not iface or "/" in iface or "\\" in iface:
            raise ValueError("bindings contains an invalid interface name")
        if not isinstance(raw, dict):
            raise ValueError("bindings.{} must be an object".format(iface))
        app = _parse_cpu_set(raw.get("app_cpus"), "{}.app_cpus".format(iface))
        irq_value = raw.get("irq_cpus")
        irq = _parse_cpu_set(irq_value, "{}.irq_cpus".format(iface)) if irq_value is not None else set()
        mem_node = raw.get("mem_node")
        if isinstance(mem_node, bool) or not isinstance(mem_node, int) or mem_node < 0:
            raise ValueError("{}.mem_node must be a non-negative integer".format(iface))
        result[iface] = {
            "app_set": app,
            "irq_set": irq,
            "mem_node": mem_node,
            "app_cpus": format_cpu_list(app),
            "irq_cpus": format_cpu_list(irq),
        }
    return result


def _scan_storage() -> Dict[str, Any]:
    try:
        processes = read_storage_processes()
    except (IOError, OSError, ValueError):
        processes = []
    cpus = set()
    allowed_sets = []
    compact = []
    for process in processes:
        thread_cpus = []
        for thread in process.get("threads", []):
            last_cpu = thread.get("last_cpu")
            if isinstance(last_cpu, int) and last_cpu >= 0:
                cpus.add(last_cpu)
                thread_cpus.append(last_cpu)
            allowed = thread.get("cpus_allowed") or []
            if allowed:
                allowed_sets.append(set(allowed))
        compact.append(
            {
                "pid": process.get("pid"),
                "comm": process.get("comm"),
                "thread_count": len(process.get("threads", [])),
                "observed_last_cpus": sorted(set(thread_cpus)),
                "commandline": process.get("commandline"),
            }
        )
    all_allowed = _allowed_cpu_set()
    unrestricted = bool(allowed_sets) and all(
        all_allowed.issubset(allowed) for allowed in allowed_sets
    )
    return {
        "processes": compact,
        "observed_cpus": sorted(cpus),
        "unrestricted_affinity_observed": unrestricted,
    }


def _request_context(req: Any) -> Dict[str, Any]:
    bindings = _parse_bindings(_get(req, "bindings"))
    online = _online_cpu_set()
    allowed = _allowed_cpu_set()
    if not online:
        raise ValueError("could not read online CPU list from /sys/devices/system/cpu/online")
    if not allowed:
        raise ValueError("could not read the current allowed CPU set")
    sibling_map = _sibling_map(online)
    protected_present = isinstance(req, dict) and "protected_cpus" in req
    if not isinstance(req, dict):
        protected_present = hasattr(req, "protected_cpus")
    protected_value = _get(req, "protected_cpus", None)
    protected = _parse_cpu_set(protected_value, "protected_cpus") if protected_value else set()
    errors = _validate_sets(bindings, online, allowed, sibling_map, protected)
    online_nodes, allowed_nodes = _memory_nodes()
    for iface, binding in bindings.items():
        node = binding["mem_node"]
        if online_nodes and node not in online_nodes:
            errors.append("{}.mem_node {} is not online".format(iface, node))
        if allowed_nodes and node not in allowed_nodes:
            errors.append("{}.mem_node {} is outside the current allowed memory nodes".format(iface, node))
    storage = _scan_storage()
    return {
        "bindings": bindings,
        "online": online,
        "allowed": allowed,
        "sibling_map": sibling_map,
        "protected": protected,
        "protected_present": protected_present,
        "errors": sorted(set(errors)),
        "storage": storage,
    }


def _probe_one(iface: str, binding: Dict[str, Any]) -> Dict[str, Any]:
    numactl = None
    for directory in os.environ.get("PATH", "").split(os.pathsep):
        candidate = os.path.join(directory, "numactl")
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            numactl = candidate
            break
    if numactl is None:
        return {"status": "BLOCKED", "error": "numactl is not installed or not in PATH"}

    expected_cpus = sorted(binding["app_set"])
    code = (
        "import json,os,subprocess,sys; "
        "p=subprocess.run([%r,'--show'],stdout=subprocess.PIPE,"
        "stderr=subprocess.PIPE,universal_newlines=True); "
        "print(json.dumps({'cpus':sorted(os.sched_getaffinity(0)),"
        "'numactl_show':p.stdout.strip(),'numactl_stderr':p.stderr.strip(),"
        "'numactl_rc':p.returncode})); sys.exit(0 if p.returncode == 0 else 3)"
    ) % numactl
    command = [
        numactl,
        "--physcpubind={}".format(binding["app_cpus"]),
        "--membind={}".format(binding["mem_node"]),
        sys.executable,
        "-c",
        code,
    ]
    try:
        completed = subprocess.run(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            universal_newlines=True,
            timeout=12.0,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {
            "status": "BLOCKED",
            "command": command,
            "error": str(exc),
        }
    try:
        payload = json.loads(completed.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        return {
            "status": "FAILED",
            "command": command,
            "exit_code": completed.returncode,
            "stdout": completed.stdout.strip(),
            "stderr": completed.stderr.strip(),
            "error": "numactl probe did not return its JSON observation",
        }
    observed = set(payload.get("cpus") or [])
    result = {
        "status": "CHECKED",
        "command": command,
        "exit_code": completed.returncode,
        "expected_cpus": expected_cpus,
        "observed_cpus": sorted(observed),
        "mem_node_requested": binding["mem_node"],
        "numactl_policy": payload.get("numactl_show"),
        "stderr": completed.stderr.strip() or payload.get("numactl_stderr"),
    }
    if completed.returncode != 0 or payload.get("numactl_rc") != 0:
        result["status"] = "FAILED"
        result["error"] = "numactl child policy probe failed"
    elif observed != set(expected_cpus):
        result["status"] = "FAILED"
        result["error"] = "child CPU affinity does not match requested app_cpus"
    return result


def _probe_bindings(bindings: Dict[str, Dict[str, Any]]) -> Dict[str, Any]:
    probes = {}
    for iface, binding in bindings.items():
        probes[iface] = _probe_one(iface, binding)
    errors = [
        "{}: {}".format(iface, probe.get("error", "numactl probe failed"))
        for iface, probe in probes.items()
        if probe.get("status") != "CHECKED"
    ]
    return {"status": "CHECKED" if not errors else "FAILED", "interfaces": probes, "errors": errors}


def _report(context: Dict[str, Any], probe: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    storage = context["storage"]
    return {
        "valid": not context["errors"],
        "errors": list(context["errors"]),
        "bindings": {
            iface: {
                "app_cpus": data["app_cpus"],
                "irq_cpus": data["irq_cpus"] or None,
                "mem_node": data["mem_node"],
                "numactl": [
                    "numactl",
                    "--physcpubind={}".format(data["app_cpus"]),
                    "--membind={}".format(data["mem_node"]),
                ],
            }
            for iface, data in context["bindings"].items()
        },
        "numactl_probe": probe,
        "observed_storage_cpus": storage["observed_cpus"],
        "storage_processes": storage["processes"],
        "storage_unrestricted_affinity_observed": storage["unrestricted_affinity_observed"],
        "protected_cpus": sorted(context["protected"]),
        "protected_cpus_supplied": context["protected_present"],
        "strict_cpu_isolation_claimed": False,
        "isolation_note": (
            "Storage stress processes are active; their observed CPUs are reported separately. "
            "The suite does not alter their affinity, and this check does not claim strict isolation."
            if storage["processes"]
            else "This check validates only the requested NIC binding and does not claim system-wide CPU isolation."
        ),
    }


def _safe_state_path(req: Any) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    run_dir = _get(req, "run_dir")
    token = _get(req, "token")
    if not isinstance(run_dir, str) or not run_dir:
        return None, None, "run_dir must name an existing directory"
    if not isinstance(token, str) or not re.fullmatch(r"[A-Za-z0-9_.-]{1,128}", token):
        return None, None, "token must contain only letters, digits, dot, underscore, or hyphen"
    path = os.path.realpath(run_dir)
    if not os.path.isdir(path):
        return None, None, "run_dir does not exist or is not a directory"
    filename = ".nic_stress_affinity_{}.json".format(token)
    return path, os.path.join(path, filename), None


def _read_irq_labels() -> Dict[int, str]:
    text = _read("/proc/interrupts") or ""
    labels = {}
    for line in text.splitlines():
        match = re.match(r"\s*(\d+):\s*(.*)$", line)
        if match:
            labels[int(match.group(1))] = match.group(2).strip()
    return labels


def _is_data_queue_label(label: str) -> bool:
    patterns = (
        r"\bmlx5_comp\d+\b",
        r"\b(?:TxRx|rx|tx|queue)[_-]?\d+\b",
        r"(?:^|[-_:])(?:rx|tx)[-_]?\d+(?:$|[-_:])",
        r"\b(?:rx|tx)[-_]queue[_-]?\d+\b",
    )
    return any(re.search(pattern, label, re.I) for pattern in patterns)


def _discover_data_irqs(iface: str) -> Tuple[Optional[str], List[Dict[str, Any]], Optional[str]]:
    device_path = "/sys/class/net/{}/device".format(iface)
    if not os.path.exists(device_path):
        return None, [], "interface {} has no PCI device link".format(iface)
    bdf = os.path.basename(os.path.realpath(device_path)).lower()
    if not re.fullmatch(r"[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]", bdf):
        return None, [], "interface {} PCI BDF could not be resolved".format(iface)
    msi_dir = "/sys/bus/pci/devices/{}/msi_irqs".format(bdf)
    if not os.path.isdir(msi_dir):
        return bdf, [], "PCI device {} has no msi_irqs directory".format(bdf)
    irq_ids = []
    for entry in glob.glob(os.path.join(msi_dir, "[0-9]*")):
        number = os.path.basename(entry)
        if number.isdigit():
            irq_ids.append(int(number))
    labels = _read_irq_labels()
    selected = []
    for irq in sorted(set(irq_ids)):
        label = labels.get(irq, "")
        belongs = bdf in label.lower() or iface.lower() in label.lower()
        if belongs and _is_data_queue_label(label):
            selected.append({"irq": irq, "label": label})
    if not selected:
        return bdf, [], "no identifiable network data-queue IRQ labels found for {} ({})".format(iface, bdf)
    return bdf, selected, None


def _irqbalance_pids() -> List[int]:
    result = []
    for path in glob.glob("/proc/[0-9]*"):
        comm = _read(os.path.join(path, "comm")) or ""
        cmdline = _read(os.path.join(path, "cmdline")) or ""
        if comm.strip().lower() == "irqbalance" or "irqbalance" in cmdline.lower():
            try:
                result.append(int(os.path.basename(path)))
            except ValueError:
                pass
    return sorted(set(result))


def _extract_banirqs(argv: List[str]) -> Set[int]:
    result = set()
    index = 0
    while index < len(argv):
        value = argv[index]
        if value == "--banirq" and index + 1 < len(argv):
            value = argv[index + 1]
            index += 1
        elif value.startswith("--banirq="):
            value = value.split("=", 1)[1]
        else:
            index += 1
            continue
        for item in value.split(","):
            if item.strip().isdigit():
                result.add(int(item.strip()))
        index += 1
    return result


def _read_irqbalance_exclusions(pids: List[int]) -> Set[int]:
    exclusions = set()
    for pid in pids:
        raw = _read("/proc/{}/cmdline".format(pid)) or ""
        exclusions.update(_extract_banirqs(raw.split("\x00")))
    for path in ("/etc/sysconfig/irqbalance", "/etc/default/irqbalance"):
        text = _read(path) or ""
        for line in text.splitlines():
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue
            match = re.match(r"(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$", stripped)
            if not match:
                continue
            key, value = match.groups()
            value = value.strip().strip("\"'")
            if key == "IRQBALANCE_BANNED_IRQS":
                for item in re.split(r"[,\s]+", value):
                    if item.isdigit():
                        exclusions.add(int(item))
            elif key in ("IRQBALANCE_ARGS", "IRQBALANCE_ARGS_EXTRA"):
                try:
                    exclusions.update(_extract_banirqs(shlex.split(value)))
                except ValueError:
                    continue
    return exclusions


def _prepare_irq_plan(bindings: Dict[str, Dict[str, Any]], tune_irq: bool) -> Tuple[List[Dict[str, Any]], List[str]]:
    plan = []
    errors = []
    if not tune_irq:
        return plan, errors
    for iface, binding in bindings.items():
        if not binding.get("irq_set"):
            errors.append("{}.irq_cpus is required when tune.irq is true".format(iface))
            continue
        bdf, candidates, error = _discover_data_irqs(iface)
        if error:
            errors.append(error)
            continue
        cpus = binding["irq_cpus"]
        for candidate in candidates:
            irq = candidate["irq"]
            affinity_path = "/proc/irq/{}/smp_affinity_list".format(irq)
            original = _read(affinity_path)
            if original is None:
                errors.append("IRQ {} ({}) affinity is not readable at {}".format(irq, candidate["label"], affinity_path))
                continue
            if not os.access(affinity_path, os.W_OK):
                errors.append("IRQ {} ({}) affinity is not writable at {}".format(irq, candidate["label"], affinity_path))
                continue
            plan.append(
                {
                    "interface": iface,
                    "bdf": bdf,
                    "irq": irq,
                    "label": candidate["label"],
                    "path": affinity_path,
                    "original": original,
                    "applied": format_cpu_list(cpus),
                }
            )
    if errors:
        return [], errors
    irqbalance = _irqbalance_pids()
    if irqbalance:
        exclusions = _read_irqbalance_exclusions(irqbalance)
        needed = {entry["irq"] for entry in plan}
        missing = sorted(needed - exclusions)
        if missing:
            errors.append(
                "irqbalance is active (PID(s) {}) and has no supported targeted --banirq exclusion for IRQ(s) {}; add targeted manual IRQ configuration before tuning"
                .format(",".join(str(pid) for pid in irqbalance), missing)
            )
            return [], errors
    return plan, errors


def _write_state(path: str, state: Dict[str, Any]) -> None:
    descriptor, temp_path = tempfile.mkstemp(prefix=".affinity-write-", dir=os.path.dirname(path))
    try:
        os.fchmod(descriptor, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump(state, handle, sort_keys=True, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp_path, path)
    except Exception:
        try:
            os.close(descriptor)
        except OSError:
            pass
        try:
            os.unlink(temp_path)
        except OSError:
            pass
        raise


def _set_affinity(path: str, value: str) -> None:
    with open(path, "w", encoding="ascii") as handle:
        handle.write(value + "\n")


def _rollback_plan(plan: List[Dict[str, Any]], state_path: str) -> List[str]:
    errors = []
    for entry in reversed(plan):
        current = _read(entry["path"])
        if current == entry["applied"]:
            try:
                _set_affinity(entry["path"], entry["original"])
            except (IOError, OSError) as exc:
                errors.append("IRQ {} rollback failed: {}".format(entry["irq"], exc))
    if not errors:
        try:
            os.unlink(state_path)
        except OSError:
            pass
    return errors


def _base_result(req: Any, context: Dict[str, Any], probe: Dict[str, Any]) -> Dict[str, Any]:
    result = _report(context, probe)
    result["status"] = "CHECKED" if result["valid"] and probe["status"] == "CHECKED" else "BLOCKED"
    return result


def apply(req: Any) -> Dict[str, Any]:
    """Validate and probe a binding; write NIC data IRQs only with explicit opt-in."""
    try:
        context = _request_context(req)
    except (ValueError, TypeError) as exc:
        return {"status": "BLOCKED", "valid": False, "errors": [str(exc)]}
    tune = _get(req, "tune", {}) or {}
    tune_irq = _get(tune, "irq", False)
    if not isinstance(tune_irq, bool):
        return {"status": "BLOCKED", "valid": False, "errors": ["tune.irq must be a boolean"]}
    probe = _probe_bindings(context["bindings"])
    result = _base_result(req, context, probe)
    if context["errors"] or probe["status"] != "CHECKED":
        return result
    if not tune_irq:
        result["irq"] = {"status": "NOT_REQUESTED", "changed": False}
        return result

    if context["storage"]["processes"] and (
        not context["protected_present"] or not context["protected"]
    ):
        result["status"] = "BLOCKED"
        result["irq"] = {
            "status": "BLOCKED",
            "changed": False,
            "error": "storage stress is active; supply the observed non-empty protected_cpus set before IRQ tuning",
        }
        result["errors"].append(result["irq"]["error"])
        return result

    run_dir, state_path, state_error = _safe_state_path(req)
    if state_error:
        result["status"] = "BLOCKED"
        result["irq"] = {"status": "BLOCKED", "changed": False, "error": state_error}
        result["errors"].append(state_error)
        return result
    if os.path.lexists(state_path):
        error = "write-ahead IRQ state already exists for this token: {}".format(state_path)
        result["status"] = "BLOCKED"
        result["irq"] = {"status": "BLOCKED", "changed": False, "error": error}
        result["errors"].append(error)
        return result

    plan, plan_errors = _prepare_irq_plan(context["bindings"], tune_irq)
    if plan_errors:
        result["status"] = "BLOCKED"
        result["irq"] = {"status": "BLOCKED", "changed": False, "errors": plan_errors}
        result["errors"].extend(plan_errors)
        return result

    state = {
        "version": 1,
        "token": _get(req, "token"),
        "run_dir": run_dir,
        "entries": plan,
    }
    try:
        _write_state(state_path, state)
    except (IOError, OSError, ValueError) as exc:
        error = "could not write IRQ write-ahead state: {}".format(exc)
        result["status"] = "BLOCKED"
        result["irq"] = {"status": "BLOCKED", "changed": False, "error": error}
        result["errors"].append(error)
        return result

    changed = []
    try:
        for entry in plan:
            _set_affinity(entry["path"], entry["applied"])
            changed.append(entry)
    except (IOError, OSError) as exc:
        rollback_errors = _rollback_plan(changed, state_path)
        error = "IRQ affinity write failed: {}".format(exc)
        result["errors"].append(error)
        result["irq"] = {
            "status": "PARTIAL" if rollback_errors else "FAILED_ROLLED_BACK",
            "changed": bool(changed),
            "error": error,
            "rollback_errors": rollback_errors,
            "state_file": state_path if rollback_errors else None,
        }
        result["status"] = "BLOCKED" if not rollback_errors else "PARTIAL"
        return result

    result["status"] = "APPLIED"
    result["irq"] = {
        "status": "APPLIED",
        "changed": True,
        "target_count": len(plan),
        "targets": [
            {"interface": entry["interface"], "bdf": entry["bdf"], "irq": entry["irq"], "label": entry["label"], "cpus": entry["applied"]}
            for entry in plan
        ],
        "state_file": state_path,
    }
    return result


def verify(req: Any) -> Dict[str, Any]:
    """Repeat CPU/memory probes and verify optional IRQ state without mutation."""
    try:
        context = _request_context(req)
    except (ValueError, TypeError) as exc:
        return {"status": "BLOCKED", "valid": False, "errors": [str(exc)]}
    probe = _probe_bindings(context["bindings"])
    result = _base_result(req, context, probe)
    if context["errors"] or probe["status"] != "CHECKED":
        return result
    tune = _get(req, "tune", {}) or {}
    tune_irq = _get(tune, "irq", False)
    if not isinstance(tune_irq, bool):
        result["status"] = "BLOCKED"
        result["errors"].append("tune.irq must be a boolean")
        return result
    if not tune_irq:
        result["irq"] = {"status": "NOT_REQUESTED", "verified": True}
        return result
    _run_dir, state_path, state_error = _safe_state_path(req)
    if state_error:
        result["status"] = "BLOCKED"
        result["errors"].append(state_error)
        result["irq"] = {"status": "BLOCKED", "verified": False, "error": state_error}
        return result
    try:
        with open(state_path, "r", encoding="utf-8") as handle:
            state = json.load(handle)
    except (IOError, OSError, ValueError) as exc:
        error = "could not read IRQ state: {}".format(exc)
        result["status"] = "BLOCKED"
        result["errors"].append(error)
        result["irq"] = {"status": "BLOCKED", "verified": False, "error": error}
        return result
    if state.get("token") != _get(req, "token"):
        error = "IRQ state token does not match request"
        result["status"] = "BLOCKED"
        result["errors"].append(error)
        result["irq"] = {"status": "BLOCKED", "verified": False, "error": error}
        return result
    mismatches = []
    for entry in state.get("entries", []):
        current = _read(entry.get("path", ""))
        if current != entry.get("applied"):
            mismatches.append(
                {
                    "irq": entry.get("irq"),
                    "expected": entry.get("applied"),
                    "observed": current,
                }
            )
    result["irq"] = {
        "status": "CHECKED" if not mismatches else "MISMATCH",
        "verified": not mismatches,
        "mismatches": mismatches,
        "state_file": state_path,
    }
    if mismatches:
        result["status"] = "BLOCKED"
        result["errors"].append("one or more owned IRQ affinities differ from the applied values")
    return result


def restore(req: Any) -> Dict[str, Any]:
    """Restore only IRQs saved by this token and only while their applied value remains."""
    run_dir, state_path, state_error = _safe_state_path(req)
    if state_error:
        return {"status": "BLOCKED", "restored": False, "errors": [state_error]}
    try:
        with open(state_path, "r", encoding="utf-8") as handle:
            state = json.load(handle)
    except (IOError, OSError, ValueError) as exc:
        if not os.path.lexists(state_path):
            return {
                "status": "RESTORED",
                "restored": [],
                "skipped": [],
                "errors": [],
                "state_file": None,
                "changed": False,
                "reason": "no IRQ affinity state exists for this token; no IRQs were changed",
            }
        return {"status": "BLOCKED", "restored": False, "errors": ["could not read IRQ state: {}".format(exc)]}
    if state.get("token") != _get(req, "token") or state.get("run_dir") != run_dir:
        return {"status": "BLOCKED", "restored": False, "errors": ["IRQ state ownership does not match request"]}

    restored = []
    skipped = []
    errors = []
    for entry in reversed(state.get("entries", [])):
        path = entry.get("path")
        irq = entry.get("irq")
        bdf = entry.get("bdf")
        current = _read(path or "")
        if current is None:
            errors.append("IRQ {} current affinity is unavailable".format(irq))
            continue
        msi_path = "/sys/bus/pci/devices/{}/msi_irqs/{}".format(bdf, irq)
        if not os.path.exists(msi_path):
            errors.append("IRQ {} is no longer assigned to saved NIC {}".format(irq, bdf))
            continue
        if current != entry.get("applied"):
            skipped.append(
                {"irq": irq, "observed": current, "reason": "current value changed outside this token; left untouched"}
            )
            continue
        try:
            _set_affinity(path, entry["original"])
            restored.append(irq)
        except (IOError, OSError) as exc:
            errors.append("IRQ {} restore failed: {}".format(irq, exc))
    if not errors and not skipped:
        try:
            os.unlink(state_path)
        except OSError as exc:
            errors.append("IRQ values restored but state file could not be removed: {}".format(exc))
    status = "RESTORED" if not errors and not skipped else ("PARTIAL" if restored else "BLOCKED")
    return {
        "status": status,
        "restored": restored,
        "skipped": skipped,
        "errors": errors,
        "state_file": state_path if os.path.exists(state_path) else None,
    }
