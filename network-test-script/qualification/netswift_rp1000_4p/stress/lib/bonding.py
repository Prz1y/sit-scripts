"""Transient Linux bonding helpers for the NIC stress suite.

The module deliberately uses only ``ip`` commands and sysfs. It does not
write NetworkManager or distribution network configuration. Every mutating
command is journaled to the run directory before it is executed so a caller
can recover a partially prepared run with :func:`restore`.
"""

import ipaddress
import json
import os
import re
import subprocess
import tempfile
import time
from typing import Any, Dict, List, Optional, Tuple


_SYS_CLASS_NET = "/sys/class/net"
_PROC_BONDING = "/proc/net/bonding"
_STATE_FILE = "bonding_state.json"
_IFNAME_RE = re.compile(r"^[A-Za-z0-9_.:-]{1,15}$")
_TOKEN_RE = re.compile(r"^[A-Za-z0-9_.-]{1,120}$")
_BDF_RE = re.compile(r"(?<![0-9a-fA-F])([0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2})\.([0-7])(?![0-9a-fA-F])")
_IFF_UP = 0x1
_LACP_COLLECTING = 0x10
_LACP_DISTRIBUTING = 0x20


class _BondingError(Exception):
    pass


def _run(argv: List[str], timeout: int = 30) -> subprocess.CompletedProcess:
    """Run one local command. Kept small and patchable for offline tests."""
    return subprocess.run(
        argv,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        timeout=timeout,
        check=False,
    )


def _result_parts(result: Any) -> Tuple[int, str, str]:
    """Accept CompletedProcess as well as simple tuples from test backends."""
    if isinstance(result, tuple):
        if len(result) == 2:
            return int(result[0]), str(result[1]), ""
        if len(result) >= 3:
            return int(result[0]), str(result[1]), str(result[2])
    if isinstance(result, dict):
        return int(result.get("returncode", 0)), str(result.get("stdout", "")), str(result.get("stderr", ""))
    return int(getattr(result, "returncode", 0)), str(getattr(result, "stdout", "")), str(getattr(result, "stderr", ""))


def _command(argv: List[str], timeout: int = 30) -> Tuple[str, str]:
    try:
        # Keep the seam patchable by small fake runners that accept only argv.
        result = _run(argv)
    except Exception as exc:
        raise _BondingError("command execution failed ({0}): {1}".format(" ".join(argv), exc))
    code, stdout, stderr = _result_parts(result)
    if code != 0:
        detail = stderr.strip() or stdout.strip() or "exit code {0}".format(code)
        raise _BondingError("command failed ({0}): {1}".format(" ".join(argv), detail))
    return stdout, stderr


def _json_command(argv: List[str]) -> Any:
    stdout, _ = _command(argv)
    try:
        return json.loads(stdout or "[]")
    except (TypeError, ValueError) as exc:
        raise _BondingError("invalid JSON from {0}: {1}".format(" ".join(argv), exc))


def _read_text(path: str) -> Optional[str]:
    try:
        with open(path, "r", encoding="ascii", errors="replace") as stream:
            return stream.read().strip()
    except (IOError, OSError):
        return None


def _read_interface(name: str) -> Optional[Dict[str, Any]]:
    """Read interface identity and mutable link state from sysfs."""
    base = os.path.join(_SYS_CLASS_NET, name)
    if not os.path.isdir(base):
        return None
    mac = _read_text(os.path.join(base, "address"))
    mtu_text = _read_text(os.path.join(base, "mtu"))
    flags_text = _read_text(os.path.join(base, "flags"))
    up = None
    if flags_text:
        try:
            up = bool(int(flags_text, 0) & _IFF_UP)
        except ValueError:
            pass
    master = None
    master_path = os.path.join(base, "master")
    if os.path.exists(master_path):
        master = os.path.basename(os.path.realpath(master_path))
    alias = _read_text(os.path.join(base, "ifalias")) or ""
    carrier_text = _read_text(os.path.join(base, "carrier"))
    carrier = None
    if carrier_text in ("0", "1"):
        carrier = carrier_text == "1"
    device_path = os.path.join(base, "device")
    real_device = os.path.realpath(device_path) if os.path.exists(device_path) else ""
    bdf_matches = _BDF_RE.findall(real_device)
    bdf = None
    card_key = None
    if bdf_matches:
        # The final BDF component is the NIC function; earlier components
        # identify bridges and can be common to otherwise separate cards.
        card_key = bdf_matches[-1][0].lower()
        bdf = "{0}.{1}".format(card_key, bdf_matches[-1][1].lower())
    numa_text = _read_text(os.path.join(real_device, "numa_node")) if real_device else None
    numa_node = None
    if numa_text is not None:
        try:
            parsed_numa = int(numa_text)
            if parsed_numa >= 0:
                numa_node = parsed_numa
        except ValueError:
            pass
    try:
        mtu = int(mtu_text) if mtu_text is not None else None
    except ValueError:
        mtu = None
    return {
        "name": name,
        "mac": mac.lower() if mac else None,
        "mtu": mtu,
        "up": up,
        "master": master,
        "alias": alias,
        "carrier": carrier,
        "ifindex": _read_text(os.path.join(base, "ifindex")),
        "bdf": bdf,
        "card_key": card_key,
        "numa_node": numa_node,
    }


def _address_snapshot(name: str) -> List[Dict[str, Any]]:
    payload = _json_command(["ip", "-j", "addr", "show", "dev", name])
    if not isinstance(payload, list) or not payload or not isinstance(payload[0], dict):
        raise _BondingError("could not read addresses for interface {0}".format(name))
    values = payload[0].get("addr_info", [])
    if not isinstance(values, list):
        raise _BondingError("invalid address data for interface {0}".format(name))
    return [dict(item) for item in values if isinstance(item, dict)]


def _parse_request(req: Any) -> Tuple[Dict[str, Any], List[str]]:
    errors: List[str] = []
    if not isinstance(req, dict):
        return {}, ["request must be a JSON object"]
    token = req.get("token")
    if not isinstance(token, str) or not _TOKEN_RE.match(token):
        errors.append("token must contain 1-120 letters, digits, dot, underscore, or hyphen")
    run_dir = req.get("run_dir")
    if not isinstance(run_dir, str) or not run_dir.strip():
        errors.append("run_dir is required")
    else:
        run_dir = os.path.abspath(run_dir)
    mode = req.get("mode")
    if isinstance(mode, bool) or not isinstance(mode, int) or mode not in (1, 2, 4, 6):
        errors.append("mode must be one of 1, 2, 4, or 6")
    bonds_raw = req.get("bonds")
    bonds: List[Dict[str, Any]] = []
    if not isinstance(bonds_raw, list) or not bonds_raw:
        errors.append("bonds must be a non-empty list")
    else:
        seen_names = set()
        seen_slaves = set()
        for index, raw in enumerate(bonds_raw):
            prefix = "bonds[{0}]".format(index)
            if not isinstance(raw, dict):
                errors.append(prefix + " must be an object")
                continue
            name = raw.get("name")
            if not isinstance(name, str) or not _IFNAME_RE.match(name):
                errors.append(prefix + ".name must be a Linux interface name of at most 15 characters")
                continue
            if name in seen_names:
                errors.append("duplicate bond name: " + name)
            seen_names.add(name)
            slaves_raw = raw.get("slaves")
            if not isinstance(slaves_raw, list) or len(slaves_raw) != 2:
                errors.append(prefix + ".slaves must contain exactly two interface names")
                continue
            slaves = []
            valid_slaves = True
            for slave in slaves_raw:
                if not isinstance(slave, str) or not _IFNAME_RE.match(slave):
                    errors.append(prefix + ".slaves contains an invalid interface name")
                    valid_slaves = False
                    continue
                if slave in slaves:
                    errors.append(prefix + ".slaves must be distinct")
                    valid_slaves = False
                if slave in seen_slaves:
                    errors.append("interface assigned to more than one bond: " + slave)
                    valid_slaves = False
                slaves.append(slave)
            seen_slaves.update(slaves)
            if not valid_slaves or len(slaves) != 2:
                continue
            address_raw = raw.get("address")
            try:
                address = str(ipaddress.ip_interface(address_raw))
            except (TypeError, ValueError):
                errors.append(prefix + ".address must be a valid IPv4 or IPv6 interface address")
                continue
            primary = raw.get("primary")
            if primary is not None and primary not in slaves:
                errors.append(prefix + ".primary must name one of its two slaves")
            reference_gbps = raw.get("reference_gbps")
            if reference_gbps is not None:
                try:
                    reference_gbps = float(reference_gbps)
                    if reference_gbps <= 0:
                        raise ValueError()
                except (TypeError, ValueError):
                    errors.append(prefix + ".reference_gbps must be a positive number when provided")
                    reference_gbps = None
            bonds.append({
                "name": name,
                "slaves": slaves,
                "address": address,
                "primary": primary,
                "reference_gbps": reference_gbps,
            })
    if seen_names.intersection(seen_slaves):
        errors.append("a bond name cannot also be one of its slaves")

    management = req.get("management_interfaces")
    if not isinstance(management, list) or any(not isinstance(v, str) or not _IFNAME_RE.match(v) for v in management):
        errors.append("management_interfaces must be a list of valid interface names")
        management = []
    allowed = req.get("allowed_interfaces")
    if not isinstance(allowed, list) or any(not isinstance(v, str) or not _IFNAME_RE.match(v) for v in allowed):
        errors.append("allowed_interfaces must be a list of valid interface names")
        allowed = []
    if len(set(management)) != len(management):
        errors.append("management_interfaces contains duplicates")
    if len(set(allowed)) != len(allowed):
        errors.append("allowed_interfaces contains duplicates")
    for bond in bonds:
        for slave in bond["slaves"]:
            if slave in management:
                errors.append("management interface cannot be a bond slave: " + slave)
            if slave not in allowed:
                errors.append("bond slave is outside allowed_interfaces: " + slave)
    for name in seen_names:
        if name in management:
            errors.append("management interface cannot be used as a bond name: " + name)

    miimon = req.get("miimon", 100)
    if isinstance(miimon, bool) or not isinstance(miimon, int) or miimon <= 0:
        errors.append("miimon must be a positive integer")
    policy = req.get("xmit_hash_policy", "layer3+4" if mode == 4 else None)
    supported_policies = ("layer2", "layer2+3", "layer3+4", "encap2+3", "encap3+4", "vlan+srcmac")
    if policy is not None and policy not in supported_policies:
        errors.append("xmit_hash_policy must be one of: " + ", ".join(supported_policies))
    if mode == 4 and policy != "layer3+4":
        errors.append("mode 4 requires xmit_hash_policy='layer3+4'")
    if mode != 1 and any(isinstance(item, dict) and item.get("primary") is not None for item in bonds):
        errors.append("primary is supported only for mode 1 (active-backup)")
    allow_existing = req.get("allow_existing_addresses", False)
    if not isinstance(allow_existing, bool):
        errors.append("allow_existing_addresses must be a boolean")
    identity = req.get("expected_identity", req.get("expected_interfaces", {}))
    if identity is None:
        identity = {}
    if not isinstance(identity, dict):
        errors.append("expected_identity must map interface names to expected bdf/mac values")
        identity = {}
    expected_bdfs = req.get("expected_bdfs", {})
    expected_macs = req.get("expected_macs", {})
    if not isinstance(expected_bdfs, dict) or not isinstance(expected_macs, dict):
        errors.append("expected_bdfs and expected_macs must be objects when provided")
        expected_bdfs, expected_macs = {}, {}
    for iface, item in identity.items():
        if not isinstance(iface, str) or not isinstance(item, dict):
            errors.append("expected_identity entries must be interface-to-object mappings")
            continue
        if item.get("bdf") is not None and not isinstance(item.get("bdf"), str):
            errors.append("expected bdf for {0} must be a string".format(iface))
        if item.get("mac") is not None and not isinstance(item.get("mac"), str):
            errors.append("expected mac for {0} must be a string".format(iface))
    if not isinstance(token, str):
        token = ""
    if not isinstance(run_dir, str):
        run_dir = ""
    normalized = {
        "token": token,
        "run_dir": run_dir,
        "mode": mode,
        "bonds": bonds,
        "management_interfaces": list(management),
        "allowed_interfaces": list(allowed),
        "miimon": miimon if isinstance(miimon, int) and not isinstance(miimon, bool) else 100,
        "xmit_hash_policy": policy,
        "allow_existing_addresses": allow_existing if isinstance(allow_existing, bool) else False,
        "expected_identity": identity,
        "expected_bdfs": expected_bdfs,
        "expected_macs": expected_macs,
    }
    try:
        timeout = float(req.get("convergence_timeout", 15))
        if timeout < 0:
            raise ValueError()
    except (TypeError, ValueError):
        errors.append("convergence_timeout must be a non-negative number")
        timeout = 15.0
    normalized["convergence_timeout"] = timeout
    return normalized, errors


def _route_devices(routes: Any) -> set:
    devices = set()
    if not isinstance(routes, list):
        raise _BondingError("default route query did not return a list")
    for route in routes:
        if not isinstance(route, dict):
            continue
        dev = route.get("dev")
        if isinstance(dev, str):
            devices.add(dev)
        for nexthop in route.get("nexthops", []) if isinstance(route.get("nexthops", []), list) else []:
            if isinstance(nexthop, dict) and isinstance(nexthop.get("dev"), str):
                devices.add(nexthop["dev"])
    return devices


def _expected_for(req: Dict[str, Any], iface: str) -> Dict[str, Optional[str]]:
    item = req["expected_identity"].get(iface, {})
    if not isinstance(item, dict):
        item = {}
    return {
        "bdf": item.get("bdf", req["expected_bdfs"].get(iface)),
        "mac": item.get("mac", req["expected_macs"].get(iface)),
    }


def _make_plan(req: Dict[str, Any]) -> Tuple[Dict[str, Any], List[str], List[str]]:
    """Capture target state and enforce all non-mutating safety checks."""
    errors: List[str] = []
    diagnostics: List[str] = []
    route_devices = _route_devices(_json_command(["ip", "-j", "route", "show", "default"]))
    target_names = []
    for bond in req["bonds"]:
        target_names.extend(bond["slaves"])
    snapshots: Dict[str, Dict[str, Any]] = {}
    infos: Dict[str, Dict[str, Any]] = {}
    for name in sorted(set(target_names)):
        info = _read_interface(name)
        if info is None:
            errors.append("interface does not exist in sysfs: " + name)
            continue
        infos[name] = info
        addresses = _address_snapshot(name)
        snapshots[name] = {
            "mac": info["mac"],
            "mtu": info["mtu"],
            "up": info["up"],
            "addresses": addresses,
            "bdf": info["bdf"],
            "card_key": info["card_key"],
            "numa_node": info["numa_node"],
        }
        if name in route_devices:
            errors.append("default-route interface cannot be a bond slave: " + name)
        if info["master"]:
            errors.append("interface already has a master ({0}): {1}".format(info["master"], name))
        if addresses and not req["allow_existing_addresses"]:
            errors.append("interface has existing addresses; allow_existing_addresses is false: " + name)
        if not info["mac"] or not info["mtu"] or info["up"] is None:
            errors.append("could not read exact MAC/MTU/admin state from sysfs: " + name)
        expected = _expected_for(req, name)
        if expected["mac"] and info["mac"] and expected["mac"].lower() != info["mac"].lower():
            errors.append("MAC identity mismatch for {0}: expected {1}, found {2}".format(name, expected["mac"], info["mac"]))
        if expected["bdf"] and info["bdf"] and expected["bdf"].lower() != info["bdf"].lower():
            errors.append("BDF identity mismatch for {0}: expected {1}, found {2}".format(name, expected["bdf"], info["bdf"]))
        if expected["bdf"] and not info["bdf"]:
            errors.append("could not verify expected BDF for interface: " + name)
        if expected["mac"] and not info["mac"]:
            errors.append("could not verify expected MAC for interface: " + name)

    for bond in req["bonds"]:
        bond_info = _read_interface(bond["name"])
        if bond_info is not None:
            errors.append("bond name already exists; refusing to adopt it: " + bond["name"])
        first, second = bond["slaves"]
        if first in infos and second in infos:
            first_card = infos[first]["card_key"]
            second_card = infos[second]["card_key"]
            first_bdf = infos[first]["bdf"]
            second_bdf = infos[second]["bdf"]
            if first_card and second_card:
                if first_card == second_card:
                    errors.append("bond slaves resolve to PCI function siblings on the same card: {0} ({1}), {2} ({3})".format(first, first_bdf, second, second_bdf))
                else:
                    diagnostics.append("cross-card identity verified for {0}/{1}: {2} and {3}".format(first, second, first_bdf, second_bdf))
            else:
                diagnostics.append("PCI card identity unavailable for {0}/{1}; cross-card relationship is unverified".format(first, second))
            first_numa = infos[first]["numa_node"]
            second_numa = infos[second]["numa_node"]
            if first_numa is not None and second_numa is not None:
                diagnostics.append("NUMA nodes for {0}/{1}: {2}/{3}".format(first, second, first_numa, second_numa))
            else:
                diagnostics.append("NUMA identity unavailable for {0}/{1}".format(first, second))
        if bond.get("primary") and bond["primary"] not in bond["slaves"]:
            errors.append("primary must be a slave of bond " + bond["name"])

    if errors:
        return {}, errors, diagnostics

    mutation_plan: List[Dict[str, Any]] = []
    ownership_aliases = {}
    for bond in req["bonds"]:
        alias = "codex:{0}:{1}".format(req["token"], bond["name"])
        ownership_aliases[bond["name"]] = alias
        mutation_plan.extend([
            {"description": "create transient bond " + bond["name"], "argv": ["ip", "link", "add", "name", bond["name"], "type", "bond", "mode", str(req["mode"]), "miimon", str(req["miimon"]) ]},
            {"description": "tag ownership for " + bond["name"], "argv": ["ip", "link", "set", "dev", bond["name"], "alias", alias]},
            {"description": "set bond MTU for " + bond["name"], "argv": ["ip", "link", "set", "dev", bond["name"], "mtu", str(min(snapshots[s]["mtu"] for s in bond["slaves"]))]},
        ])
        if req["xmit_hash_policy"] is not None:
            mutation_plan.append({"description": "set transmit hash policy for " + bond["name"], "argv": ["ip", "link", "set", "dev", bond["name"], "type", "bond", "xmit_hash_policy", req["xmit_hash_policy"]]})
        for slave in bond["slaves"]:
            mutation_plan.extend([
                {"description": "set slave down: " + slave, "argv": ["ip", "link", "set", "dev", slave, "down"]},
                {"description": "clear slave addresses: " + slave, "argv": ["ip", "address", "flush", "dev", slave]},
                {"description": "enslave interface: " + slave, "argv": ["ip", "link", "set", "dev", slave, "master", bond["name"]]},
            ])
        if bond.get("primary"):
            mutation_plan.append({"description": "set primary slave for " + bond["name"], "argv": ["ip", "link", "set", "dev", bond["name"], "type", "bond", "primary", bond["primary"]]})
        mutation_plan.extend([
            {"description": "assign bond address: " + bond["name"], "argv": ["ip", "address", "add", bond["address"], "dev", bond["name"]]},
            {"description": "set bond up: " + bond["name"], "argv": ["ip", "link", "set", "dev", bond["name"], "up"]},
        ])
        for slave in bond["slaves"]:
            mutation_plan.append({"description": "set slave up: " + slave, "argv": ["ip", "link", "set", "dev", slave, "up"]})

    state = {
        "version": 1,
        "token": req["token"],
        "status": "PREPARING",
        "mode": req["mode"],
        "miimon": req["miimon"],
        "xmit_hash_policy": req["xmit_hash_policy"],
        "allow_existing_addresses": req["allow_existing_addresses"],
        "bonds": req["bonds"],
        "interfaces": snapshots,
        "ownership_aliases": ownership_aliases,
        "created_bonds": [],
        "created_ifindices": {},
        "mutation_plan": mutation_plan,
        "journal": [],
        "updated_at": time.time(),
    }
    return state, [], diagnostics


def _state_path(req: Dict[str, Any]) -> str:
    return os.path.join(req["run_dir"], _STATE_FILE)


def _write_state(path: str, state: Dict[str, Any]) -> None:
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    state["updated_at"] = time.time()
    fd, temporary = tempfile.mkstemp(prefix=".bonding-state-", suffix=".tmp", dir=directory)
    try:
        if hasattr(os, "fchmod"):
            os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(state, stream, indent=2, sort_keys=True)
            stream.write("\n")
        os.replace(temporary, path)
    except Exception:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise


def _load_state(path: str) -> Dict[str, Any]:
    try:
        with open(path, "r", encoding="utf-8") as stream:
            state = json.load(stream)
    except (IOError, OSError, ValueError) as exc:
        raise _BondingError("cannot load bonding state {0}: {1}".format(path, exc))
    if not isinstance(state, dict) or state.get("version") != 1:
        raise _BondingError("bonding state has an unsupported format")
    return state


def _recorded_mutation(state: Dict[str, Any], path: str, description: str, argv: List[str]) -> None:
    entry = {"description": description, "argv": list(argv), "state": "intent"}
    state.setdefault("journal", []).append(entry)
    _write_state(path, state)
    try:
        result = _run(argv)
        code, stdout, stderr = _result_parts(result)
    except Exception as exc:
        entry["state"] = "error"
        entry["error"] = str(exc)
        _write_state(path, state)
        raise _BondingError("{0}: {1}".format(description, exc))
    entry["returncode"] = code
    if code == 0:
        entry["state"] = "done"
    else:
        entry["state"] = "error"
        entry["error"] = stderr.strip() or stdout.strip() or "exit code {0}".format(code)
    _write_state(path, state)
    if code != 0:
        raise _BondingError("{0}: {1}".format(description, entry["error"]))


def _run_plan(state: Dict[str, Any], path: str) -> None:
    for action in state["mutation_plan"]:
        _recorded_mutation(state, path, action["description"], action["argv"])
        if action["description"].startswith("create transient bond "):
            bond_name = action["description"].split("create transient bond ", 1)[1]
            if bond_name not in state.setdefault("created_bonds", []):
                state["created_bonds"].append(bond_name)
            info = _read_interface(bond_name)
            if info is not None and info.get("ifindex") is not None:
                state.setdefault("created_ifindices", {})[bond_name] = str(info["ifindex"])
            _write_state(path, state)
        if action["description"].startswith("tag ownership for "):
            bond_name = action["description"].split("tag ownership for ", 1)[1]
            state.setdefault("owned_bonds", []).append(bond_name)
            _write_state(path, state)


def _response(status: str, errors: Optional[List[str]] = None, diagnostics: Optional[List[str]] = None) -> Dict[str, Any]:
    return {"status": status, "errors": errors or [], "diagnostics": diagnostics or []}


def prepare(req: Dict[str, Any]) -> Dict[str, Any]:
    """Create temporary bonds and journal enough state for exact restoration."""
    normalized, errors = _parse_request(req)
    if errors:
        return _response("BLOCKED", errors)
    path = _state_path(normalized)
    if os.path.exists(path):
        try:
            old = _load_state(path)
        except _BondingError as exc:
            return _response("BLOCKED", [str(exc)])
        if old.get("token") != normalized["token"]:
            return _response("BLOCKED", ["run directory already contains bonding state owned by another token"])
        return _response("BLOCKED", ["bonding state already exists; verify or restore the existing run before preparing again"])
    try:
        state, preflight_errors, diagnostics = _make_plan(normalized)
    except _BondingError as exc:
        return _response("BLOCKED", [str(exc)])
    if preflight_errors:
        return _response("BLOCKED", preflight_errors, diagnostics)
    try:
        _write_state(path, state)
    except Exception as exc:
        return _response("BLOCKED", ["failed to save write-ahead bonding state: {0}".format(exc)], diagnostics)
    try:
        _run_plan(state, path)
        state["status"] = "READY"
        _write_state(path, state)
        for bond in state["bonds"]:
            if bond.get("reference_gbps") is not None:
                diagnostics.append("reference_gbps={0} for {1} is metadata only; carrier readiness does not assert throughput".format(bond["reference_gbps"], bond["name"]))
        return _response("READY", [], diagnostics)
    except _BondingError as exc:
        state["status"] = "PARTIAL"
        state.setdefault("errors", []).append(str(exc))
        try:
            _write_state(path, state)
        except Exception:
            pass
        return _response("BLOCKED", ["partial bond setup: {0}".format(exc), "write-ahead state retained at {0}; call restore with the same request and token".format(path)], diagnostics)


def _mode4_converged(bond: Dict[str, Any], interfaces: Dict[str, Dict[str, Any]]) -> Tuple[bool, List[str]]:
    details = []
    proc_path = os.path.join(_PROC_BONDING, bond["name"])
    try:
        with open(proc_path, "r", encoding="utf-8", errors="replace") as stream:
            proc_text = stream.read()
    except (IOError, OSError) as exc:
        return False, ["cannot read {0}: {1}".format(proc_path, exc)]
    aggregator_ids = []
    current_slave = None
    slave_aggregators: Dict[str, int] = {}
    for line in proc_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("Slave Interface:"):
            current_slave = stripped.split(":", 1)[1].strip()
        elif stripped.startswith("Aggregator ID:"):
            try:
                value = int(stripped.split(":", 1)[1].strip(), 0)
                aggregator_ids.append(value)
                if current_slave:
                    slave_aggregators[current_slave] = value
            except ValueError:
                pass
    if not aggregator_ids or not any(value > 0 for value in aggregator_ids):
        details.append("bond has no active LACP aggregator ID in /proc/net/bonding")
    for slave in bond["slaves"]:
        if slave not in slave_aggregators:
            details.append("slave is not present in /proc/net/bonding: " + slave)
        base = os.path.join(_SYS_CLASS_NET, slave, "bonding_slave")
        aggregator = _read_text(os.path.join(base, "ad_aggregator_id"))
        actor_state = _read_text(os.path.join(base, "ad_actor_oper_port_state"))
        if aggregator is None or actor_state is None:
            details.append("LACP actor state unavailable in sysfs for " + slave)
            continue
        try:
            agg_id = int(aggregator, 0)
            port_state = int(actor_state, 0)
        except ValueError:
            details.append("invalid LACP sysfs state for " + slave)
            continue
        if agg_id <= 0:
            details.append("no active aggregator for " + slave)
        proc_agg = slave_aggregators.get(slave)
        if proc_agg is not None and proc_agg != agg_id:
            details.append("aggregator mismatch for {0}: proc={1}, sysfs={2}".format(slave, proc_agg, agg_id))
        if not (port_state & _LACP_COLLECTING):
            details.append("LACP collecting is not set for " + slave)
        if not (port_state & _LACP_DISTRIBUTING):
            details.append("LACP distributing is not set for " + slave)
    if len(set(value for value in aggregator_ids if value > 0)) > 1:
        details.append("slaves are reported in different LACP aggregators")
    return not details, details


def verify(req: Dict[str, Any]) -> Dict[str, Any]:
    """Check that the owned bonds and links are ready for the caller's test."""
    normalized, errors = _parse_request(req)
    if errors:
        return _response("BLOCKED", errors)
    path = _state_path(normalized)
    try:
        state = _load_state(path)
    except _BondingError as exc:
        return _response("BLOCKED", [str(exc)])
    if state.get("token") != normalized["token"]:
        return _response("BLOCKED", ["bonding state token does not match this request"])
    if state.get("status") not in ("READY", "PREPARING", "PARTIAL"):
        return _response("BLOCKED", ["bonding state is not prepared"])
    if state.get("bonds") != normalized["bonds"] or state.get("mode") != normalized["mode"]:
        return _response("BLOCKED", ["request does not match the saved bonding configuration"])
    errors = []
    for bond in normalized["bonds"]:
        info = _read_interface(bond["name"])
        expected_alias = state.get("ownership_aliases", {}).get(bond["name"])
        if info is None:
            errors.append("transient bond is missing: " + bond["name"])
            continue
        if info["alias"] != expected_alias:
            errors.append("bond ownership alias mismatch: " + bond["name"])
        for slave in bond["slaves"]:
            slave_info = _read_interface(slave)
            if slave_info is None:
                errors.append("slave is missing: " + slave)
            elif slave_info["master"] != bond["name"]:
                errors.append("slave is not attached to expected bond: " + slave)
            elif slave_info["carrier"] is False and normalized["mode"] != 4:
                errors.append("no carrier on bond slave: " + slave)
        if info["carrier"] is False and normalized["mode"] != 4:
            errors.append("no carrier on bond: " + bond["name"])
    if errors:
        return _response("BLOCKED", errors)
    if normalized["mode"] == 4:
        deadline = time.monotonic() + normalized["convergence_timeout"]
        last_details: List[str] = []
        while True:
            last_details = []
            all_ready = True
            for bond in normalized["bonds"]:
                ready, details = _mode4_converged(bond, state.get("interfaces", {}))
                bond_info = _read_interface(bond["name"])
                if bond_info is None or bond_info["carrier"] is False:
                    ready = False
                    details.append("bond carrier is not up: " + bond["name"])
                for slave in bond["slaves"]:
                    slave_info = _read_interface(slave)
                    if slave_info is None or slave_info["carrier"] is False:
                        ready = False
                        details.append("slave carrier is not up: " + slave)
                if not ready:
                    all_ready = False
                    last_details.extend(details)
            if all_ready:
                return _response("READY", [], ["802.3ad aggregator and collecting/distributing state verified"])
            if time.monotonic() >= deadline:
                return _response("BLOCKED", ["802.3ad did not converge before timeout"] + last_details)
            time.sleep(0.5)
    diagnostics = ["link carrier and slave attachment verified; reference_gbps is not treated as a throughput result"]
    return _response("READY", [], diagnostics)


def _restore_address_argv(item: Dict[str, Any], iface: str) -> Optional[List[str]]:
    local = item.get("local")
    prefixlen = item.get("prefixlen")
    if not isinstance(local, str) or not isinstance(prefixlen, int):
        return None
    argv = ["ip", "address", "add", "{0}/{1}".format(local, prefixlen)]
    peer = item.get("peer")
    if isinstance(peer, str):
        argv.extend(["peer", peer])
    broadcast = item.get("broadcast")
    if isinstance(broadcast, str):
        argv.extend(["broadcast", broadcast])
    scope = item.get("scope")
    if isinstance(scope, str) and scope not in ("global", "global-link"):
        argv.extend(["scope", scope])
    label = item.get("label")
    if isinstance(label, str) and label != iface:
        argv.extend(["label", label])
    argv.extend(["dev", iface])
    return argv


def _restore_mutation(state: Dict[str, Any], path: str, description: str, argv: List[str], errors: List[str]) -> bool:
    try:
        _recorded_mutation(state, path, description, argv)
        return True
    except _BondingError as exc:
        errors.append(str(exc))
        return False


def _is_owned_bond(state: Dict[str, Any], name: str, info: Dict[str, Any]) -> bool:
    expected_alias = state.get("ownership_aliases", {}).get(name)
    if expected_alias and info.get("alias") == expected_alias:
        return True
    # If setting the alias failed after a successful `ip link add`, the
    # successful write-ahead journal entry plus the unchanged ifindex still
    # proves that this is the transient link created by this run. A different
    # non-empty alias or a replaced ifindex is never adopted.
    if info.get("alias"):
        return False
    if name not in state.get("created_bonds", []):
        return False
    expected_ifindex = state.get("created_ifindices", {}).get(name)
    current_ifindex = info.get("ifindex")
    if expected_ifindex is None or current_ifindex is None or str(current_ifindex) != str(expected_ifindex):
        return False
    return any(
        isinstance(entry, dict)
        and entry.get("description") == "create transient bond " + name
        and entry.get("state") == "done"
        and entry.get("returncode") == 0
        for entry in state.get("journal", [])
    )


def restore(req: Dict[str, Any]) -> Dict[str, Any]:
    """Remove only token-owned transient bonds and restore their original links."""
    normalized, errors = _parse_request(req)
    if errors:
        return _response("BLOCKED", errors)
    path = _state_path(normalized)
    if not os.path.exists(path):
        return _response("RESTORED", [], ["no bonding state exists; no interfaces were changed"])
    try:
        state = _load_state(path)
    except _BondingError as exc:
        return _response("BLOCKED", [str(exc)])
    if state.get("token") != normalized["token"]:
        return _response("BLOCKED", ["bonding state token does not match; refusing to restore another run"])
    if state.get("status") == "RESTORED":
        return _response("RESTORED", [], ["bonding state was already restored"])
    saved_bonds = state.get("bonds", [])
    if not isinstance(saved_bonds, list) or saved_bonds != normalized["bonds"]:
        return _response("BLOCKED", ["request bond list does not match saved bonding state"])

    errors = []
    owned = []
    for bond in saved_bonds:
        info = _read_interface(bond["name"])
        if info is None:
            continue
        if not _is_owned_bond(state, bond["name"], info):
            errors.append("bond exists without this run's ownership alias; leaving it untouched: " + bond["name"])
        else:
            owned.append(bond)
    if errors:
        return _response("BLOCKED", errors)

    # Preflight all slaves before mutating any of them. A slave attached to a
    # different master may have been reassigned after this run and is hands off.
    for bond in saved_bonds:
        for slave in bond["slaves"]:
            info = _read_interface(slave)
            if info is None:
                errors.append("saved slave is missing; cannot restore: " + slave)
            elif info["master"] not in (None, bond["name"]):
                errors.append("slave now has a different master; leaving it untouched: {0} -> {1}".format(slave, info["master"]))
    if errors:
        return _response("BLOCKED", errors)

    # Detach and delete only bonds whose live alias proves this token owns them.
    for bond in owned:
        current = _read_interface(bond["name"])
        if current is None or not _is_owned_bond(state, bond["name"], current):
            errors.append("ownership changed during restore; leaving bond untouched: " + bond["name"])
            continue
        for slave in bond["slaves"]:
            info = _read_interface(slave)
            if info is not None and info["master"] == bond["name"]:
                _restore_mutation(state, path, "detach owned slave " + slave, ["ip", "link", "set", "dev", slave, "nomaster"], errors)
        _restore_mutation(state, path, "flush transient bond addresses " + bond["name"], ["ip", "address", "flush", "dev", bond["name"]], errors)
        _restore_mutation(state, path, "bring transient bond down " + bond["name"], ["ip", "link", "set", "dev", bond["name"], "down"], errors)
        # Recheck the alias immediately before deletion to avoid deleting a
        # replacement interface if another actor changed the network state.
        current = _read_interface(bond["name"])
        if current is not None and _is_owned_bond(state, bond["name"], current):
            _restore_mutation(state, path, "delete owned transient bond " + bond["name"], ["ip", "link", "delete", "dev", bond["name"], "type", "bond"], errors)
        elif current is not None:
            errors.append("ownership changed before bond deletion; left interface untouched: " + bond["name"])

    for iface, snapshot in state.get("interfaces", {}).items():
        info = _read_interface(iface)
        if info is None:
            errors.append("saved interface disappeared; could not restore: " + iface)
            continue
        if info["master"]:
            expected_bond = next((b["name"] for b in saved_bonds if iface in b["slaves"]), None)
            if info["master"] != expected_bond:
                errors.append("interface acquired another master during restore; left untouched: " + iface)
                continue
            _restore_mutation(state, path, "detach remaining owned slave " + iface, ["ip", "link", "set", "dev", iface, "nomaster"], errors)
        _restore_mutation(state, path, "set interface down for restoration " + iface, ["ip", "link", "set", "dev", iface, "down"], errors)
        _restore_mutation(state, path, "restore MTU " + iface, ["ip", "link", "set", "dev", iface, "mtu", str(snapshot["mtu"])], errors)
        if snapshot.get("mac"):
            _restore_mutation(state, path, "restore MAC " + iface, ["ip", "link", "set", "dev", iface, "address", snapshot["mac"]], errors)
        _restore_mutation(state, path, "flush current addresses " + iface, ["ip", "address", "flush", "dev", iface], errors)
        for addr in snapshot.get("addresses", []):
            addr_argv = _restore_address_argv(addr, iface)
            if addr_argv:
                _restore_mutation(state, path, "restore address on " + iface, addr_argv, errors)
            else:
                errors.append("saved address could not be reconstructed for {0}: {1}".format(iface, addr))
        if snapshot.get("up"):
            _restore_mutation(state, path, "restore interface up state " + iface, ["ip", "link", "set", "dev", iface, "up"], errors)
        else:
            _restore_mutation(state, path, "restore interface down state " + iface, ["ip", "link", "set", "dev", iface, "down"], errors)

    if errors:
        state["status"] = "RESTORE_PARTIAL"
        state["restore_errors"] = errors
        try:
            _write_state(path, state)
        except Exception:
            pass
        return _response("BLOCKED", errors + ["write-ahead state retained at {0}".format(path)])
    state["status"] = "RESTORED"
    state.pop("restore_errors", None)
    try:
        _write_state(path, state)
    except Exception as exc:
        return _response("BLOCKED", ["interfaces were restored but state finalization failed: {0}".format(exc)])
    return _response("RESTORED", [], ["owned bonds removed and original interface MAC/MTU/admin/address state restored"])

