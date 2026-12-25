#!/usr/bin/env python3
"""Peer-side IPMI power-on guardian for AC power-cycle tests.

Polls a target server's BMC via `ipmitool -I lanplus` using credentials supplied
through environment variables (`IPMI_PASSWORD` and optionally `BMC_USER`). When
the target transitions to `off` and stays off for at least `--off-dwell`
seconds, issues `chassis power on` until the requested cycle count completes.
"""

import argparse
import datetime as dt
try:
    import fcntl
except ImportError:  # Non-POSIX (e.g. local Windows dry tests)
    fcntl = None
import getpass
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time
from typing import Dict, Optional, Tuple


DEFAULT_DMI_SERIAL_PATH = Path("/sys/class/dmi/id/product_serial")


def normalize_guid(value: str) -> str:
    """Normalize a GUID/UUID string for case-insensitive comparison."""
    return re.sub(r"[^0-9a-fA-F]", "", value).lower()


def redact(text: str, secret: str) -> str:
    """Scrub secret material from command output."""
    text = text.strip()
    if secret:
        text = text.replace(secret, "[redacted]")
    return text


def emit_event(log_path: Optional[Path], kind: str, **fields) -> None:
    """Write one structured JSONL event to stdout and optional log file."""
    entry = {"time": dt.datetime.now().astimezone().isoformat(), "event": kind, **fields}
    line = json.dumps(entry, ensure_ascii=False)
    if log_path is not None:
        log_path.parent.mkdir(parents=True, exist_ok=True)
        with log_path.open("a", encoding="utf-8") as handle:
            handle.write(line + "\n")
    print(line, flush=True)


def run_ipmi(bmc: str, user: str, password: str, *args: str, timeout: int = 12) -> Tuple[int, str, str]:
    """Execute one ipmitool command with password read from env `-E`."""
    argv = [
        "ipmitool",
        "-I",
        "lanplus",
        "-N",
        "2",
        "-R",
        "2",
        "-H",
        bmc,
        "-U",
        user,
        "-E",
        *args,
    ]
    env = os.environ.copy()
    env["IPMI_PASSWORD"] = password
    try:
        proc = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, env=env)
        return proc.returncode, redact(proc.stdout, password), redact(proc.stderr, password)
    except subprocess.TimeoutExpired:
        return 124, "", "IPMI timeout"


def parse_power_state(stdout: str) -> Optional[str]:
    """Return 'on', 'off', or None from `chassis power status` output."""
    match = re.search(r"Chassis Power is (on|off)\b", stdout, re.IGNORECASE)
    return match.group(1).lower() if match else None


def verify_guardian_identity(expected_serial: str, dmi_path: Path = DEFAULT_DMI_SERIAL_PATH) -> None:
    """Verify the peer host's own DMI serial when `--guardian-serial` is given."""
    if not expected_serial:
        return
    if not dmi_path.is_file():
        raise SystemExit(f"Guardian DMI serial path not found: {dmi_path}")
    actual = dmi_path.read_text(encoding="utf-8", errors="replace").strip()
    if actual != expected_serial:
        raise SystemExit(f"Guardian serial mismatch: expected={expected_serial!r} actual={actual!r}")


def verify_target_identity(
    bmc: str,
    user: str,
    password: str,
    expected_guid: str,
    expected_serial: str,
    log_path: Optional[Path],
) -> Dict[str, str]:
    """Confirm target BMC identity via `mc guid` and/or `fru print 0`."""
    verified: Dict[str, str] = {}
    if expected_guid:
        rc, out, err = run_ipmi(bmc, user, password, "mc", "guid")
        match = re.search(r"System GUID\s*:\s*([0-9a-fA-F-]+)", out)
        actual_guid = match.group(1) if match else ""
        if rc != 0 or not actual_guid or normalize_guid(actual_guid) != normalize_guid(expected_guid):
            emit_event(
                log_path,
                "IDENTITY_CHECK_FAILED",
                target_bmc=bmc,
                check="mc_guid",
                expected=expected_guid,
                actual=actual_guid,
                exit_code=rc,
                error=err or out,
            )
            raise SystemExit(1)
        verified["target_guid"] = actual_guid

    if expected_serial:
        rc, out, err = run_ipmi(bmc, user, password, "fru", "print", "0")
        match = re.search(r"Product Serial\s*:\s*(.+)", out)
        actual_serial = match.group(1).strip() if match else ""
        if rc != 0 or actual_serial != expected_serial:
            emit_event(
                log_path,
                "IDENTITY_CHECK_FAILED",
                target_bmc=bmc,
                check="fru_serial",
                expected=expected_serial,
                actual=actual_serial,
                exit_code=rc,
                error=err or out,
            )
            raise SystemExit(1)
        verified["target_serial"] = actual_serial

    return verified


def acquire_lock(lock_path: Optional[Path]):
    """Acquire a non-blocking exclusive lock for the target BMC watcher."""
    if lock_path is None or fcntl is None:
        return None
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    handle = lock_path.open("a", encoding="utf-8")
    try:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError as exc:
        handle.close()
        raise SystemExit(f"Another guardian holds lock {lock_path}: {exc}")
    return handle


def load_config(config_path: Optional[str]) -> dict:
    """Load optional JSON configuration defaults."""
    if not config_path:
        return {}
    data = json.loads(Path(config_path).read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise SystemExit(f"Config root must be a JSON object: {config_path}")
    return data


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="External IPMI AC power-on guardian")
    parser.add_argument("--config", help="Optional JSON config file providing default values")
    parser.add_argument("--bmc", help="Target BMC IP/host (or env BMC_HOST)")
    parser.add_argument("--user", help="Target BMC username (or env BMC_USER)")
    parser.add_argument("--expected-guid", default="", help="Expected BMC `mc guid` UUID")
    parser.add_argument("--expected-serial", default="", help="Expected BMC FRU `Product Serial`")
    parser.add_argument("--guardian-serial", default="", help="Expected guardian DMI `product_serial`")
    parser.add_argument("--log", help="JSONL event log path")
    parser.add_argument("--cycles", type=int, default=200, help="Target power-off/on cycles (default: 200)")
    parser.add_argument("--off-dwell", type=int, default=30, help="Seconds to stay off before power-on (default: 30)")
    parser.add_argument("--poll", type=int, default=5, help="IPMI status polling interval seconds (default: 5)")
    parser.add_argument("--retry-interval", type=int, default=30, help="Seconds between power-on retries while off (default: 30)")
    parser.add_argument("--heartbeat", type=int, default=300, help="Seconds between idle on heartbeats (default: 300)")
    parser.add_argument("--idle-timeout", type=int, default=0, help="Exit if no cycle activity for N seconds; 0 disables (default: 0)")
    parser.add_argument("--stop-file", help="Gracefully stop when this file exists")
    parser.add_argument("--lock-file", help="Exclusive flock path (default: /run/lock/ipmi_ac_guardian_<bmc>.lock)")
    parser.add_argument("--no-lock", action="store_true", help="Disable flock locking")
    parser.add_argument("--check-only", action="store_true", help="Verify identity and power-on state, then exit")
    return parser


def resolve_args(parser: argparse.ArgumentParser) -> argparse.Namespace:
    args = parser.parse_args()
    cfg = load_config(args.config)
    selected = cfg.get("selected_target", {}) if isinstance(cfg.get("selected_target"), dict) else {}

    bmc_explicit = bool(args.bmc)
    if not bmc_explicit:
        args.bmc = selected.get("bmc_ip") or cfg.get("bmc") or os.environ.get("BMC_HOST", "")
        args.expected_guid = args.expected_guid or selected.get("system_guid") or cfg.get("expected_guid", "")
        args.expected_serial = args.expected_serial or selected.get("serial") or cfg.get("expected_serial", "")
    else:
        targets = cfg.get("targets", {}) if isinstance(cfg.get("targets"), dict) else {}
        matched = next((t for t in targets.values() if isinstance(t, dict) and t.get("bmc_ip") == args.bmc), {})
        args.expected_guid = args.expected_guid or matched.get("system_guid", "")
        args.expected_serial = args.expected_serial or matched.get("serial", "")

    args.user = args.user or cfg.get("bmc_user") or os.environ.get("BMC_USER", "")
    args.guardian_serial = args.guardian_serial or cfg.get("guardian_serial", "")

    for field in ("cycles", "off_dwell", "poll", "retry_interval", "heartbeat", "idle_timeout"):
        cli_default = parser.get_default(field)
        if getattr(args, field) == cli_default and field in cfg:
            setattr(args, field, int(cfg[field]))

    if not args.bmc:
        parser.error("Missing target BMC IP: pass --bmc, --config, or set BMC_HOST")
    if not args.user:
        parser.error("Missing BMC username: pass --user or set BMC_USER")
    if args.cycles < 1 or args.poll < 1 or args.off_dwell < 0 or args.retry_interval < 1:
        parser.error("Invalid numeric cycle/timing parameter")
    return args


def get_password(check_only: bool) -> str:
    password = os.environ.get("IPMI_PASSWORD", "")
    if password:
        return password
    if not check_only and sys.stdin.isatty():
        password = getpass.getpass("IPMI password: ")
    if not password:
        raise SystemExit("Missing required environment variable: IPMI_PASSWORD")
    return password


def watch_loop(args: argparse.Namespace, password: str, log_path: Optional[Path], identity: Dict[str, str]) -> int:
    stop_path = Path(args.stop_file) if args.stop_file else None
    stop_requested = False

    off_since: Optional[float] = None
    last_command: Optional[float] = None
    pending = False
    wakes = 0
    outage = False
    last_activity = time.monotonic()
    last_heartbeat = 0.0

    def handle_signal(signum, _frame):
        nonlocal stop_requested
        stop_requested = True
        emit_event(log_path, "STOPPED", signal=signum, observed_power_cycles=wakes)
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGINT, handle_signal)

    while not stop_requested:
        if stop_path is not None and stop_path.exists():
            emit_event(log_path, "WATCH_STOPPED", reason="stop_file", observed_power_cycles=wakes, **identity)
            return 0

        now = time.monotonic()
        rc, out, err = run_ipmi(args.bmc, args.user, password, "chassis", "power", "status")
        state = parse_power_state(out) if rc == 0 else None

        if state is None:
            if not outage:
                emit_event(
                    log_path,
                    "STATUS_UNAVAILABLE",
                    exit_code=rc,
                    output=out,
                    error=err,
                    observed_power_cycles=wakes,
                )
                outage = True
            time.sleep(args.poll)
            continue

        if outage:
            emit_event(log_path, "STATUS_RECOVERED", power_status=state, observed_power_cycles=wakes)
            outage = False

        if state == "off":
            if off_since is None:
                off_since = now
                last_command = None
                pending = False
                last_activity = now
                emit_event(log_path, "POWER_OFF_OBSERVED", cycle=wakes + 1, **identity)
            if now - off_since >= args.off_dwell and (last_command is None or now - last_command >= args.retry_interval):
                if stop_path is not None and stop_path.exists():
                    continue
                on_rc, on_out, on_err = run_ipmi(args.bmc, args.user, password, "chassis", "power", "on")
                last_command = time.monotonic()
                last_activity = last_command
                if on_rc == 0:
                    pending = True
                emit_event(
                    log_path,
                    "POWER_ON_REQUEST",
                    cycle=wakes + 1,
                    exit_code=on_rc,
                    output=on_out,
                    error=on_err,
                    off_seconds=round(now - off_since, 1),
                    **identity,
                )
        elif off_since is not None:
            wakes += 1
            last_activity = now
            emit_event(
                log_path,
                "POWER_ON_OBSERVED",
                completed_power_cycles=wakes,
                triggered_by_watcher=pending,
                off_seconds=round(now - off_since, 1),
                **identity,
            )
            off_since = None
            last_command = None
            pending = False
            if wakes >= args.cycles:
                emit_event(log_path, "WATCH_COMPLETE", observed_power_cycles=wakes, **identity)
                return 0
        else:
            if args.heartbeat > 0 and now - last_heartbeat >= args.heartbeat:
                emit_event(log_path, "HEARTBEAT", power_status="on", observed_power_cycles=wakes, **identity)
                last_heartbeat = now
            if args.idle_timeout > 0 and now - last_activity > args.idle_timeout:
                emit_event(log_path, "IDLE_TIMEOUT", observed_power_cycles=wakes, **identity)
                return 2

        time.sleep(args.poll)

    return 0


def main() -> int:
    parser = build_parser()
    args = resolve_args(parser)
    password = get_password(args.check_only)
    log_path = Path(args.log) if args.log else None

    verify_guardian_identity(args.guardian_serial)
    safe_bmc = re.sub(r"[^0-9A-Za-z._-]", "_", args.bmc)
    lock_path = None if args.no_lock else Path(args.lock_file or f"/run/lock/ipmi_ac_guardian_{safe_bmc}.lock")
    lock_handle = acquire_lock(lock_path)

    try:
        identity = verify_target_identity(
            args.bmc,
            args.user,
            password,
            args.expected_guid,
            args.expected_serial,
            log_path,
        )
        rc, out, err = run_ipmi(args.bmc, args.user, password, "chassis", "power", "status")
        state = parse_power_state(out) if rc == 0 else None
        if state != "on":
            emit_event(
                log_path,
                "PRECHECK_FAILED",
                target_bmc=args.bmc,
                exit_code=rc,
                output=out,
                error=err,
                **identity,
            )
            return 1

        emit_event(
            log_path,
            "PRECHECK_OK",
            target_bmc=args.bmc,
            power_status=out,
            cycles=args.cycles,
            off_dwell=args.off_dwell,
            poll=args.poll,
            idle_timeout=args.idle_timeout,
            **identity,
        )
        if args.check_only:
            return 0
        return watch_loop(args, password, log_path, identity)
    finally:
        if lock_handle is not None:
            lock_handle.close()


if __name__ == "__main__":
    raise SystemExit(main())
