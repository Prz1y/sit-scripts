"""Read-only host and NIC inventory for the NIC stress suite.

This module intentionally uses only the Python 3.8 standard library and
read-only Linux interfaces.  It does not change link state, IRQ routing, or
system configuration.
"""

from __future__ import print_function

import glob
import os
import re
import shlex
import shutil
import socket
import subprocess
from typing import Any, Dict, List, Optional, Set, Tuple


_TOOL_SPECS = {
    "iperf2": ("iperf", ["--version"]),
    "numactl": ("numactl", ["--version"]),
    "sar": ("sar", ["-V"]),
    "ip": ("ip", ["-Version"]),
    "ethtool": ("ethtool", ["--version"]),
    "ib_write_bw": ("ib_write_bw", ["--version"]),
    "ipmitool": ("ipmitool", ["-V"]),
}


def _read_text(path: str) -> Optional[str]:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read().strip()
    except (IOError, OSError):
        return None


def _read_int(path: str) -> Optional[int]:
    value = _read_text(path)
    if value is None:
        return None
    try:
        return int(value, 10)
    except (TypeError, ValueError):
        return None


def _run(argv: List[str], timeout: float = 4.0) -> Dict[str, Any]:
    try:
        result = subprocess.run(
            argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            universal_newlines=True,
            timeout=timeout,
            check=False,
        )
        return {
            "stdout": result.stdout.strip(),
            "stderr": result.stderr.strip(),
            "exit_code": result.returncode,
        }
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"stdout": "", "stderr": str(exc), "exit_code": None}


def _tool_inventory() -> Dict[str, Dict[str, Any]]:
    tools = {}
    for name, spec in _TOOL_SPECS.items():
        binary, version_args = spec
        path = shutil.which(binary)
        if path is None:
            tools[name] = {
                "binary": binary,
                "path": None,
                "command": None,
                "version": None,
                "exit_code": None,
            }
            continue
        command = [path] + list(version_args)
        result = _run(command, timeout=5.0)
        version = result["stdout"] or result["stderr"] or None
        tools[name] = {
            "binary": binary,
            "path": path,
            "command": command,
            "version": version[:2048] if version else None,
            "exit_code": result["exit_code"],
        }
    return tools


def parse_cpu_list(value: str) -> Set[int]:
    """Parse a Linux CPU-list string such as ``0-3,8,10-11``."""
    result = set()
    if not value:
        return result
    for item in value.split(","):
        item = item.strip()
        if not item:
            continue
        match = re.fullmatch(r"(\d+)(?:-(\d+))?", item)
        if match is None:
            return set()
        first = int(match.group(1))
        last = int(match.group(2) or first)
        if last < first:
            return set()
        result.update(range(first, last + 1))
    return result


def _cpu_allowed_set() -> Set[int]:
    get_affinity = getattr(os, "sched_getaffinity", None)
    if get_affinity is not None:
        try:
            return set(get_affinity(0))
        except (OSError, AttributeError):
            pass
    status = _read_text("/proc/self/status") or ""
    for line in status.splitlines():
        if line.startswith("Cpus_allowed_list:"):
            return parse_cpu_list(line.split(":", 1)[1].strip())
    return set()


def _cpu_topology() -> List[Dict[str, Any]]:
    online = parse_cpu_list(_read_text("/sys/devices/system/cpu/online") or "")
    allowed = _cpu_allowed_set()
    result = []
    for cpu_path in sorted(
        glob.glob("/sys/devices/system/cpu/cpu[0-9]*"),
        key=lambda path: int(re.search(r"cpu(\d+)$", path).group(1)),
    ):
        match = re.search(r"cpu(\d+)$", cpu_path)
        if match is None:
            continue
        cpu = int(match.group(1))
        node = None
        for node_path in glob.glob(os.path.join(cpu_path, "node[0-9]*")):
            node_match = re.search(r"node(\d+)$", node_path)
            if node_match:
                node = int(node_match.group(1))
                break
        siblings_value = _read_text(
            os.path.join(cpu_path, "topology", "thread_siblings_list")
        )
        siblings = sorted(parse_cpu_list(siblings_value or "")) or [cpu]
        result.append(
            {
                "cpu": cpu,
                "node": node,
                "package": _read_int(
                    os.path.join(cpu_path, "topology", "physical_package_id")
                ),
                "core": _read_int(os.path.join(cpu_path, "topology", "core_id")),
                "siblings": siblings,
                "online": cpu in online,
                "allowed": cpu in allowed,
            }
        )
    return result


def _parse_link_addresses(iface: str, ip_path: Optional[str]) -> List[Dict[str, str]]:
    if not ip_path:
        return []
    output = _run([ip_path, "-o", "address", "show", "dev", iface])["stdout"]
    addresses = []
    for line in output.splitlines():
        fields = line.split()
        for index, field in enumerate(fields[:-1]):
            if field in ("inet", "inet6"):
                addresses.append(
                    {
                        "family": "ipv4" if field == "inet" else "ipv6",
                        "address": fields[index + 1],
                    }
                )
    return addresses


def _safe_iface_name(value: Any) -> Optional[str]:
    if not isinstance(value, str) or not value or value in (".", ".."):
        return None
    if "/" in value or "\\" in value or "\x00" in value:
        return None
    return value


def _resolve_device(path: str) -> Optional[str]:
    try:
        resolved = os.path.realpath(path)
    except OSError:
        return None
    name = os.path.basename(resolved)
    if re.fullmatch(r"[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]", name):
        return name.lower()
    return None


def _rdma_for_iface(iface_device: Optional[str]) -> List[Dict[str, Any]]:
    if not iface_device:
        return []
    result = []
    for device_path in sorted(glob.glob("/sys/class/infiniband/*")):
        device = os.path.basename(device_path)
        if _resolve_device(os.path.join(device_path, "device")) != iface_device:
            continue
        for port_path in sorted(glob.glob(os.path.join(device_path, "ports", "[0-9]*"))):
            port_match = re.search(r"ports/(\d+)$", port_path)
            if port_match is None:
                continue
            gids = []
            gid_dir = os.path.join(port_path, "gids")
            for gid_path in sorted(
                glob.glob(os.path.join(gid_dir, "[0-9]*")),
                key=lambda path: int(os.path.basename(path))
                if os.path.basename(path).isdigit()
                else -1,
            ):
                index = os.path.basename(gid_path)
                gids.append(
                    {
                        "index": int(index) if index.isdigit() else index,
                        "value": _read_text(gid_path),
                        "type": _read_text(
                            os.path.join(port_path, "gid_attrs", "types", index)
                        ),
                    }
                )
            result.append(
                {
                    "device": device,
                    "port": int(port_match.group(1)),
                    "gids": gids,
                }
            )
    return result


def _interface_inventory(iface: str, ip_path: Optional[str]) -> Dict[str, Any]:
    base = os.path.join("/sys/class/net", iface)
    if not os.path.isdir(base):
        return {"status": "MISSING", "error": "interface not found in /sys/class/net"}
    flags_text = _read_text(os.path.join(base, "flags")) or "0"
    try:
        flags = int(flags_text, 0)
    except ValueError:
        flags = 0
    state = _read_text(os.path.join(base, "operstate"))
    device_path = os.path.join(base, "device")
    bdf = _resolve_device(device_path)
    numa_node = _read_int(os.path.join(device_path, "numa_node"))
    if numa_node is not None and numa_node < 0:
        numa_node = None
    speed = _read_int(os.path.join(base, "speed"))
    if speed is not None and speed < 0:
        speed = None
    permanent_result=_run(['ethtool','-P',iface])
    permanent_match=re.search(r'(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}',permanent_result.get('stdout',''))
    return {
        "status": "CHECKED",
        "bdf": bdf,
        "mac": _read_text(os.path.join(base, "address")),
        "permanent_mac": permanent_match.group(0).lower() if permanent_match else None,
        "mtu": _read_int(os.path.join(base, "mtu")),
        "addresses": _parse_link_addresses(iface, ip_path),
        "up": state == "up",
        "admin_up": bool(flags & 0x1),
        "operstate": state,
        "speed_mbps": speed,
        "numa_node": numa_node,
        "rdma": _rdma_for_iface(bdf),
    }


def _parse_route_tokens(output: str) -> Dict[str, str]:
    fields = output.split()
    result = {}
    if fields and fields[0] == "default":
        result["destination"] = "default"
    elif fields:
        result["destination"] = fields[0]
    index = 1
    while index + 1 < len(fields):
        key = fields[index]
        if key in ("via", "dev", "src", "proto", "metric", "table", "scope", "prefsrc"):
            result[key] = fields[index + 1]
            index += 2
        else:
            index += 1
    return result


def _management_interfaces(ip_path: Optional[str]) -> List[Dict[str, Any]]:
    if not ip_path:
        return []
    result = []
    seen = set()
    for family, command in (("ipv4", "-4"), ("ipv6", "-6")):
        output = _run([ip_path, "-o", command, "route", "show", "default"])["stdout"]
        for line in output.splitlines():
            route = _parse_route_tokens(line)
            iface = route.get("dev")
            if not iface:
                continue
            key = ("default_route", family, iface)
            if key in seen:
                continue
            seen.add(key)
            result.append(
                {
                    "interface": iface,
                    "source": "default_route",
                    "family": family,
                    "route": route,
                }
            )

    ssh_connection = os.environ.get("SSH_CONNECTION", "").split()
    if len(ssh_connection) >= 3:
        server_ip = ssh_connection[2]
        try:
            import ipaddress

            parsed_ip = ipaddress.ip_address(server_ip)
        except ValueError:
            parsed_ip = None
        if parsed_ip is not None:
            family_flag = "-6" if parsed_ip.version == 6 else "-4"
            output = _run([ip_path, family_flag, "route", "get", server_ip])["stdout"]
            for line in output.splitlines():
                route = _parse_route_tokens(line)
                iface = route.get("dev")
                if not iface:
                    continue
                key = ("ssh_connection_route", parsed_ip.version, iface)
                if key in seen:
                    continue
                seen.add(key)
                result.append(
                    {
                        "interface": iface,
                        "source": "ssh_connection_route",
                        "family": "ipv4" if parsed_ip.version == 4 else "ipv6",
                        "server_ip": server_ip,
                        "local_ip": route.get("src"),
                        "route": route,
                    }
                )
    return result


def _parse_proc_stat(text: str) -> Tuple[Optional[int], Optional[int]]:
    """Return (start_ticks, last_cpu) from a /proc/*/stat line."""
    closing = text.rfind(")")
    if closing < 0:
        return None, None
    fields = text[closing + 1 :].strip().split()
    try:
        # The first token after comm is field 3 (state).
        return int(fields[19]), int(fields[36])
    except (IndexError, ValueError):
        return None, None


def _sanitize_argv(argv: List[str]) -> List[str]:
    clean = []
    hide_next = False
    executable = os.path.basename(argv[0]).lower() if argv else ""
    secret_names = re.compile(
        r"^(?:password|passwd|pwd|token|secret|credential|api[_-]?key)$", re.I
    )
    secret_inline = re.compile(
        r"(?i)(--?(?:password|passwd|pwd|token|secret|credential|api[_-]?key)\s*=\s*)[^\s]+"
    )
    for arg in argv:
        if hide_next:
            clean.append("<redacted>")
            hide_next = False
            continue
        if "=" in arg:
            name, _value = arg.split("=", 1)
            if secret_names.fullmatch(name.lstrip("-")):
                clean.append(name + "=<redacted>")
                continue
        if secret_names.fullmatch(arg.lstrip("-")) or arg.lower() in (
            "--password",
            "--passwd",
            "--pwd",
            "--token",
            "--secret",
            "--credential",
            "--api-key",
        ):
            clean.append(arg)
            hide_next = True
            continue
        if executable == "sshpass" and arg == "-p":
            clean.append(arg)
            hide_next = True
            continue
        clean.append(secret_inline.sub(r"\1<redacted>", arg))
    return clean


def read_storage_processes(proc_root: str = "/proc") -> List[Dict[str, Any]]:
    """Read storage stress process/thread state without signaling any process."""
    result = []
    for pid_path in sorted(glob.glob(os.path.join(proc_root, "[0-9]*")), key=lambda p: int(os.path.basename(p))):
        pid_text = os.path.basename(pid_path)
        if not pid_text.isdigit():
            continue
        pid = int(pid_text)
        raw_cmdline = _read_text(os.path.join(pid_path, "cmdline"))
        if raw_cmdline is None:
            continue
        argv = raw_cmdline.split("\x00")
        while argv and argv[-1] == "":
            argv.pop()
        comm = _read_text(os.path.join(pid_path, "comm")) or ""
        folded = " ".join(argv + [comm]).lower()
        if not any(
            marker in folded
            for marker in ("fio", "nvme_stress", "nvme-stress", "/dev/nvme")
        ):
            continue
        process_start, _process_cpu = _parse_proc_stat(
            _read_text(os.path.join(pid_path, "stat")) or ""
        )
        sanitized_argv = _sanitize_argv(argv)
        commandline = " ".join(shlex.quote(part) for part in sanitized_argv)
        threads = []
        for task_path in sorted(
            glob.glob(os.path.join(pid_path, "task", "[0-9]*")),
            key=lambda path: int(os.path.basename(path)),
        ):
            tid_text = os.path.basename(task_path)
            if not tid_text.isdigit():
                continue
            tid = int(tid_text)
            status = _read_text(os.path.join(task_path, "status")) or ""
            allowed = None
            for line in status.splitlines():
                if line.startswith("Cpus_allowed_list:"):
                    allowed = sorted(parse_cpu_list(line.split(":", 1)[1].strip()))
                    break
            start_ticks, last_cpu = _parse_proc_stat(
                _read_text(os.path.join(task_path, "stat")) or ""
            )
            threads.append(
                {
                    "tid": tid,
                    "cpus_allowed": allowed or [],
                    "last_cpu": last_cpu,
                    "start_ticks": start_ticks,
                }
            )
        result.append(
            {
                "pid": pid,
                "comm": comm,
                "commandline": commandline,
                "start_ticks": process_start,
                "threads": threads,
            }
        )
    return result


def _interrupt_labels() -> Dict[int, str]:
    text = _read_text("/proc/interrupts") or ""
    result = {}
    for line in text.splitlines():
        match = re.match(r"\s*(\d+):\s*(.*)$", line)
        if match:
            result[int(match.group(1))] = match.group(2).strip()
    return result


def _storage_pci_irqs() -> List[Dict[str, Any]]:
    labels = _interrupt_labels()
    result = []
    for device_path in sorted(glob.glob("/sys/bus/pci/devices/*")):
        class_value = _read_text(os.path.join(device_path, "class"))
        if not class_value or not class_value.lower().startswith("0x01"):
            continue
        bdf = os.path.basename(device_path).lower()
        node = _read_int(os.path.join(device_path, "numa_node"))
        if node is not None and node < 0:
            node = None
        irq_values = []
        msi_dir = os.path.join(device_path, "msi_irqs")
        if os.path.isdir(msi_dir):
            for entry in glob.glob(os.path.join(msi_dir, "[0-9]*")):
                irq = os.path.basename(entry)
                if irq.isdigit():
                    irq_values.append(int(irq))
        if not irq_values:
            legacy = _read_int(os.path.join(device_path, "irq"))
            if legacy:
                irq_values.append(legacy)
        irqs = []
        for irq in sorted(set(irq_values)):
            affinity = _read_text(
                os.path.join("/proc/irq", str(irq), "smp_affinity_list")
            )
            irqs.append(
                {
                    "irq": irq,
                    "label": labels.get(irq),
                    "affinity_list": affinity,
                }
            )
        result.append(
            {
                "bdf": bdf,
                "class": class_value,
                "numa_node": node,
                "irqs": irqs,
            }
        )
    return result


def _request_value(req: Any, key: str, default: Any = None) -> Any:
    if isinstance(req, dict):
        return req.get(key, default)
    return getattr(req, key, default)


def collect(req: Any) -> Dict[str, Any]:
    """Collect requested NICs, CPU topology, management routes, and storage use."""
    requested = _request_value(req, "interfaces", [])
    if requested is None:
        requested = []
    if not isinstance(requested, (list, tuple)):
        raise ValueError("req.interfaces must be a list")

    tools = _tool_inventory()
    ip_path = tools.get("ip", {}).get("path")
    interfaces = {}
    for value in requested:
        iface = _safe_iface_name(value)
        if iface is None:
            key = str(value)
            interfaces[key] = {"status": "INVALID", "error": "invalid interface name"}
            continue
        interfaces[iface] = _interface_inventory(iface, ip_path)

    chassis_serial = (
        _read_text("/sys/class/dmi/id/product_serial")
        or _read_text("/sys/class/dmi/id/board_serial")
    )
    machine_id = _read_text("/etc/machine-id") or _read_text(
        "/var/lib/dbus/machine-id"
    )
    return {
        "status": "CHECKED",
        "chassis_serial": chassis_serial,
        "hostname": socket.gethostname(),
        "machine_id": machine_id,
        "tools": tools,
        "interfaces": interfaces,
        "cpu_topology": _cpu_topology(),
        "management_interfaces": _management_interfaces(ip_path),
        "storage_processes": read_storage_processes(),
        "storage_pci_irqs": _storage_pci_irqs(),
    }
