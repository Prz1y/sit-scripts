"""Targeted, reversible NIC channel tuning. No global IRQ/service changes."""

import json
import os
import re
import subprocess
import tempfile

_STATE = "channel_tuning_state.json"
_IFACE = re.compile(r"^[A-Za-z0-9_.:-]{1,15}$")
_TOKEN = re.compile(r"^[A-Za-z0-9_.-]{1,120}$")
_BDF = re.compile(r"([0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7])$")
_CHANNELS = ("RX", "TX", "Other", "Combined")


def _run(argv):
    return subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          universal_newlines=True, timeout=20, check=False)


def _parts(result):
    if isinstance(result, tuple):
        return int(result[0]), str(result[1]), str(result[2] if len(result) > 2 else "")
    return int(result.returncode), str(result.stdout or ""), str(result.stderr or "")


def parse_channels(text):
    """Parse ethtool -l output into maximums/current RX, TX, Other, Combined."""
    sections = {"maximums": {}, "current": {}}
    section = None
    for line in text.splitlines():
        lowered = line.strip().lower()
        if lowered.startswith("pre-set maximums:"):
            section = "maximums"
            continue
        if lowered.startswith("current hardware settings:"):
            section = "current"
            continue
        match = re.match(r"\s*(RX|TX|Other|Combined):\s*(\S+)", line, re.I)
        if section and match:
            raw = match.group(2)
            try:
                value = int(raw, 10)
            except ValueError:
                value = None
            key = next(name for name in _CHANNELS if name.lower() == match.group(1).lower())
            sections[section][key] = value
    return sections


def _read_interface(name):
    base = "/sys/class/net/{}".format(name)
    if not os.path.isdir(base):
        return None
    def read(path):
        try:
            with open(path, "r", encoding="ascii", errors="replace") as stream:
                return stream.read().strip()
        except OSError:
            return None
    device = os.path.join(base, "device")
    real = os.path.realpath(device) if os.path.exists(device) else ""
    match = _BDF.search(real)
    master_path = os.path.join(base, "master")
    return {
        "mac": (read(os.path.join(base, "address")) or "").lower(),
        "bdf": match.group(1).lower() if match else None,
        "master": os.path.basename(os.path.realpath(master_path)) if os.path.exists(master_path) else None,
    }


def _state_path(req, create=False):
    if not isinstance(req, dict):
        raise ValueError("request must be an object")
    token, run_dir = req.get("token"), req.get("run_dir")
    if not isinstance(token, str) or not _TOKEN.fullmatch(token):
        raise ValueError("invalid ownership token")
    if not isinstance(run_dir, str) or not os.path.isabs(run_dir):
        raise ValueError("run_dir must be absolute")
    run_dir = os.path.realpath(run_dir)
    if create:
        os.makedirs(run_dir, exist_ok=True)
    if not os.path.isdir(run_dir):
        raise ValueError("run_dir does not exist")
    return run_dir, os.path.join(run_dir, _STATE)


def _default_routes():
    result = _run(["ip", "-j", "route", "show", "default"])
    code, stdout, stderr = _parts(result)
    if code:
        raise ValueError("cannot inspect default routes: {}".format(stderr.strip() or code))
    try:
        routes = json.loads(stdout or "[]")
    except ValueError as exc:
        raise ValueError("invalid default route JSON: {}".format(exc))
    if not isinstance(routes, list):
        raise ValueError("default route response is not a list")
    return {entry.get("dev") for entry in routes if isinstance(entry, dict) and entry.get("dev")}


def _preflight(req):
    names = req.get("interfaces")
    if not isinstance(names, list) or not names:
        raise ValueError("interfaces must be a non-empty list")
    if any(not isinstance(name, str) or not _IFACE.fullmatch(name) for name in names):
        raise ValueError("invalid interface name")
    if len(set(names)) != len(names):
        raise ValueError("interfaces contains duplicates")
    management = req.get("management_interfaces", [])
    if not isinstance(management, list) or any(not isinstance(x, str) for x in management):
        raise ValueError("management_interfaces must be a list of names")
    protected = set(management) | _default_routes()
    if protected.intersection(names):
        raise ValueError("refusing channel tuning on management/default-route interface(s): {}".format(sorted(protected.intersection(names))))
    expected = req.get("expected_macs", {})
    if not isinstance(expected, dict):
        raise ValueError("expected_macs must be an object")
    plan = []
    target = req["combined_channels"]
    for name in names:
        info = _read_interface(name)
        if not info or not info.get("mac") or not info.get("bdf"):
            raise ValueError("{} identity (MAC/BDF) is unavailable".format(name))
        if name not in expected or str(expected[name]).lower() != info["mac"]:
            raise ValueError("{} MAC does not match expected_macs".format(name))
        if info.get("master"):
            raise ValueError("{} is already attached to master {}".format(name, info["master"]))
        result = _run(["ethtool", "-l", name])
        code, stdout, stderr = _parts(result)
        if code:
            raise ValueError("ethtool -l {} failed: {}".format(name, stderr.strip() or code))
        parsed = parse_channels(stdout)
        maximum = parsed["maximums"].get("Combined")
        current = parsed["current"]
        if maximum is None or maximum <= 0 or target > maximum:
            raise ValueError("{} combined channel target {} exceeds/unsupported by maximum {}".format(name, target, maximum))
        if not current or current.get("Combined") is None:
            raise ValueError("{} current Combined channel count is unavailable".format(name))
        if current["Combined"] <= 0 and not (current.get("RX") is not None and current.get("TX") is not None):
            raise ValueError("{} original channel layout cannot be restored".format(name))
        plan.append({"interface": name, "mac": info["mac"], "bdf": info["bdf"],
                     "original": current, "target": target})
    return plan


def _atomic_json(path, value):
    fd, temp = tempfile.mkstemp(prefix=".channels-", dir=os.path.dirname(path))
    try:
        try:
            os.fchmod(fd, 0o600)
        except (AttributeError, OSError):
            pass
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(value, stream, sort_keys=True, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, path)
    except Exception:
        try:
            os.close(fd)
        except OSError:
            pass
        try:
            os.unlink(temp)
        except OSError:
            pass
        raise


def _read_channels(name):
    result = _run(["ethtool", "-l", name])
    code, stdout, stderr = _parts(result)
    if code:
        raise ValueError("ethtool -l {} failed: {}".format(name, stderr.strip() or code))
    return parse_channels(stdout)["current"]


def _restore_command(name, original):
    combined = original.get("Combined")
    if combined is not None and combined > 0:
        return ["ethtool", "-L", name, "combined", str(combined)]
    rx, tx = original.get("RX"), original.get("TX")
    if rx is None or tx is None:
        raise ValueError("{} split RX/TX original layout is incomplete".format(name))
    argv = ["ethtool", "-L", name, "rx", str(rx), "tx", str(tx)]
    if original.get("Other") is not None:
        argv.extend(["other", str(original["Other"])])
    return argv


def apply(req):
    tune = req.get("tune", {}) if isinstance(req, dict) else {}
    target = tune.get("combined_channels") if isinstance(tune, dict) else None
    if target is None:
        return {"status": "READY", "changed": False, "reason": "combined channel tuning not requested"}
    if isinstance(target, bool) or not isinstance(target, int) or target < 1:
        return {"status": "BLOCKED", "changed": False, "error": "combined_channels must be a positive integer"}
    try:
        run_dir, state_path = _state_path(req, create=True)
        if os.path.lexists(state_path):
            raise ValueError("channel tuning state already exists; restore it before retry")
        plan = _preflight(dict(req, combined_channels=target))
        state = {"version": 1, "token": req["token"], "run_dir": run_dir,
                 "status": "APPLYING", "entries": plan}
        _atomic_json(state_path, state)
    except Exception as exc:
        return {"status": "BLOCKED", "changed": False, "error": str(exc)}

    changed = []
    attempted = []
    for entry in plan:
        if entry["original"].get("Combined") == target:
            continue
        attempted.append(entry["interface"])
        result = _run(["ethtool", "-L", entry["interface"], "combined", str(target)])
        code, _stdout, stderr = _parts(result)
        if code:
            state["status"] = "PARTIAL"
            state["error"] = "ethtool -L {} failed: {}".format(entry["interface"], stderr.strip() or code)
            _atomic_json(state_path, state)
            return {"status": "BLOCKED", "changed": bool(attempted), "attempted_interfaces": attempted, "error": state["error"], "state_file": state_path}
        try:
            if _read_channels(entry["interface"]).get("Combined") != target:
                raise ValueError("read-back Combined count differs from requested value")
        except Exception as exc:
            state["status"] = "PARTIAL"
            state["error"] = "channel read-back failed for {}: {}".format(entry["interface"], exc)
            _atomic_json(state_path, state)
            return {"status": "BLOCKED", "changed": bool(attempted), "attempted_interfaces": attempted, "error": state["error"], "state_file": state_path}
        changed.append(entry["interface"])
    state["status"] = "APPLIED"
    state["changed_interfaces"] = changed
    _atomic_json(state_path, state)
    return {"status": "READY", "changed": bool(changed), "interfaces": changed, "state_file": state_path}


def restore(req):
    try:
        run_dir, state_path = _state_path(req)
    except Exception as exc:
        return {"status": "RESTORE_FAILED", "errors": [str(exc)]}
    if not os.path.exists(state_path):
        return {"status": "RESTORED", "changed": False, "interfaces": []}
    try:
        with open(state_path, "r", encoding="utf-8") as stream:
            state = json.load(stream)
        if state.get("token") != req.get("token") or state.get("run_dir") != run_dir:
            raise ValueError("channel state ownership does not match request")
        protected = set(req.get("management_interfaces", [])) | _default_routes()
        for entry in state.get("entries", []):
            name = entry["interface"]
            if name in protected:
                raise ValueError("refusing restore on management/default-route interface {}".format(name))
            info = _read_interface(name)
            if not info or info.get("mac") != entry.get("mac") or info.get("bdf") != entry.get("bdf"):
                raise ValueError("{} MAC/BDF changed; refusing channel restore".format(name))
            if info.get("master"):
                raise ValueError("{} is attached to master {}; detach before channel restore".format(name, info["master"]))
        current_by_name = {}
        for entry in state.get("entries", []):
            name = entry["interface"]
            current = _read_channels(name)
            if current != entry["original"] and current.get("Combined") != entry.get("target"):
                raise ValueError("{} channels changed outside this token; leaving untouched".format(name))
            current_by_name[name] = current
        restored = []
        for entry in reversed(state.get("entries", [])):
            name = entry["interface"]
            current = current_by_name[name]
            original = entry["original"]
            if current == original:
                continue
            argv = _restore_command(name, original)
            code, _stdout, stderr = _parts(_run(argv))
            if code:
                raise ValueError("restore failed for {}: {}".format(name, stderr.strip() or code))
            if _read_channels(name) != original:
                raise ValueError("restore read-back differs from saved layout for {}".format(name))
            restored.append(name)
        os.unlink(state_path)
        return {"status": "RESTORED", "changed": bool(restored), "interfaces": restored}
    except Exception as exc:
        return {"status": "RESTORE_FAILED", "errors": [str(exc)], "state_file": state_path}
