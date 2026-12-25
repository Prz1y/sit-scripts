"""Owned, lease-controlled traffic job runner (Python 3.8, stdlib only)."""
from __future__ import print_function

import copy
import datetime
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from typing import Any, Dict, List, Optional, Tuple


_STATE_NAME = "state.json"
_LEASE_NAME = "lease"
_WORKER_READY_NAME = ".worker-ready.json"
_STOP_NAME = ".stop-request.json"
_JOB_ID_RE = re.compile(r"^[A-Za-z0-9_.-]+$")
_NUMBER_RE = re.compile(r"(?:\d+(?:\.\d*)?|\.\d+)")
_RATE_RE = re.compile(r"(" + _NUMBER_RE.pattern + r")\s*([KMGT]?bits/sec)", re.IGNORECASE)
_INTERVAL_RE = re.compile(
    r"^\s*\[\s*(?P<stream>SUM(?:-\d+)?|\d+)\s*\]\s*"
    r"(?P<start>\d+(?:\.\d+)?)\s*-\s*(?P<end>\d+(?:\.\d+)?)\s+sec\b",
    re.IGNORECASE,
)


def _utc_now() -> str:
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")


def _atomic_json(path: str, value: Dict[str, Any]) -> None:
    directory = os.path.dirname(path) or "."
    fd, temporary = tempfile.mkstemp(prefix=".traffic-", suffix=".tmp", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as stream:
            json.dump(value, stream, ensure_ascii=False, sort_keys=True)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    except Exception:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise


def _read_json(path: str) -> Optional[Dict[str, Any]]:
    try:
        with open(path, "r", encoding="utf-8") as stream:
            value = json.load(stream)
        return value if isinstance(value, dict) else None
    except (OSError, ValueError):
        return None


def _proc_identity(pid: int) -> Optional[Dict[str, Any]]:
    """Return a PID reuse guard and process group where the OS exposes them."""
    if pid <= 0:
        return None
    if os.name == "nt":
        try:
            import ctypes
            from ctypes import wintypes

            class FILETIME(ctypes.Structure):
                _fields_ = [("dwLowDateTime", wintypes.DWORD), ("dwHighDateTime", wintypes.DWORD)]

            kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
            kernel32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
            kernel32.OpenProcess.restype = wintypes.HANDLE
            kernel32.GetProcessTimes.argtypes = [
                wintypes.HANDLE,
                ctypes.POINTER(FILETIME),
                ctypes.POINTER(FILETIME),
                ctypes.POINTER(FILETIME),
                ctypes.POINTER(FILETIME),
            ]
            kernel32.GetProcessTimes.restype = wintypes.BOOL
            kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
            kernel32.CloseHandle.restype = wintypes.BOOL
            handle = kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
            if not handle:
                return None
            creation = FILETIME()
            exit_time = FILETIME()
            kernel_time = FILETIME()
            user_time = FILETIME()
            try:
                if not kernel32.GetProcessTimes(
                    handle,
                    ctypes.byref(creation),
                    ctypes.byref(exit_time),
                    ctypes.byref(kernel_time),
                    ctypes.byref(user_time),
                ):
                    return None
                start_ticks = (creation.dwHighDateTime << 32) | creation.dwLowDateTime
                return {"start_ticks": int(start_ticks), "pgid": None, "state": "R"}
            finally:
                kernel32.CloseHandle(handle)
        except Exception:
            return None
    try:
        with open("/proc/{}/stat".format(pid), "r", encoding="ascii") as stream:
            raw = stream.read()
        # comm is parenthesized and can contain spaces and ')'; parse from the final ')'.
        tail = raw[raw.rfind(")") + 1 :].split()
        if len(tail) < 20:
            return None
        return {"state": tail[0], "pgid": int(tail[2]), "start_ticks": int(tail[19])}
    except (OSError, ValueError, IndexError):
        return None


def _record_matches(record: Dict[str, Any]) -> bool:
    try:
        pid = int(record.get("pid"))
    except (TypeError, ValueError):
        return False
    current = _proc_identity(pid)
    if current is None:
        return False
    expected_ticks = record.get("start_ticks")
    if expected_ticks is not None and current.get("start_ticks") != expected_ticks:
        return False
    expected_pgid = record.get("pgid")
    if expected_pgid is not None and current.get("pgid") != expected_pgid:
        return False
    return current.get("state") != "Z"


def _new_process_group_kwargs() -> Dict[str, Any]:
    if os.name == "nt":
        return {"creationflags": getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)}
    return {"start_new_session": True}


def _signal_owned(record: Dict[str, Any], signum: int) -> bool:
    """Signal only a PID whose start time and process group still match our record."""
    if not _record_matches(record):
        return False
    try:
        pid = int(record["pid"])
        pgid = record.get("pgid")
        if os.name != "nt" and pgid is not None:
            os.killpg(int(pgid), signum)
        else:
            os.kill(pid, signum)
        return True
    except (OSError, ProcessLookupError, PermissionError, ValueError):
        return False


def _tail(path: str, max_bytes: int = 8192) -> str:
    try:
        with open(path, "rb") as stream:
            stream.seek(0, os.SEEK_END)
            end = stream.tell()
            stream.seek(max(0, end - max_bytes), os.SEEK_SET)
            return stream.read().decode("utf-8", "replace")
    except OSError:
        return ""


def _safe_argv(argv: List[str]) -> List[str]:
    """Keep useful command evidence while masking common inline password forms."""
    result = []
    hide_next = False
    for item in argv:
        text = str(item)
        if hide_next:
            result.append("<redacted>")
            hide_next = False
            continue
        if text.lower() in ("--password", "--pass", "-password"):
            result.append(text)
            hide_next = True
            continue
        if re.match(r"^(--password|--pass|password)=", text, re.IGNORECASE):
            result.append(text.split("=", 1)[0] + "=<redacted>")
            continue
        result.append(text)
    return result


def _rate_to_gbps(value: float, unit: str) -> float:
    prefix = unit.lower().replace("bits/sec", "")
    factor = {"": 1e-9, "k": 1e-6, "m": 1e-3, "g": 1.0, "t": 1e3}.get(prefix, 1e-9)
    return value * factor


def parse_iperf_samples(text: str, duration_seconds: Optional[float] = None) -> List[Dict[str, float]]:
    """Parse iperf2/iperf3 interval output, preferring [SUM] over stream rows."""
    intervals: Dict[Tuple[float, float], Dict[str, Any]] = {}
    expected = float(duration_seconds) if duration_seconds is not None else None
    for line in text.splitlines():
        match = _INTERVAL_RE.search(line)
        if not match or re.search(r"\b(sender|receiver)\b", line, re.IGNORECASE):
            continue
        rate_matches = list(_RATE_RE.finditer(line))
        if not rate_matches:
            continue
        rate_match = rate_matches[-1]
        start = float(match.group("start"))
        end = float(match.group("end"))
        if end <= start:
            continue
        # iperf commonly prints one final 0-to-runtime summary in addition to intervals.
        # Exclude that full-window row so it cannot double-count the interval samples.
        if expected and expected > 1.5 and start <= 0.1 and end >= expected * 0.90:
            continue
        key = (start, end)
        bucket = intervals.setdefault(key, {"sum": None, "streams": {}})
        gbps = _rate_to_gbps(float(rate_match.group(1)), rate_match.group(2))
        stream = match.group("stream").upper()
        if stream.startswith("SUM"):
            bucket["sum"] = gbps
        else:
            bucket["streams"][stream] = gbps
    samples: List[Dict[str, float]] = []
    for (start, end), values in sorted(intervals.items()):
        if values["sum"] is not None:
            gbps = values["sum"]
        else:
            gbps = sum(values["streams"].values())
        if gbps >= 0:
            samples.append({"start_seconds": start, "end_seconds": end, "gbps": gbps})
    return samples


def _rdma_unit_factor(header: str) -> float:
    lowered = header.lower()
    if "gbytes/sec" in lowered or "gbyte/sec" in lowered:
        return 8.0
    if "mbytes/sec" in lowered or "mbyte/sec" in lowered:
        return 0.008
    if "gbits/sec" in lowered or "gbit/sec" in lowered or "gb/sec" in lowered:
        return 1.0
    if "mbits/sec" in lowered or "mbit/sec" in lowered:
        return 0.001
    if "mb/sec" in lowered:
        return 0.008
    return 1.0


def parse_rdma_reports(text: str) -> List[Dict[str, Any]]:
    """Parse perftest report_gbits rows (bytes, iterations, peak, average)."""
    reports: List[Dict[str, Any]] = []
    header = ""
    for line in text.splitlines():
        if "bw" in line.lower() and ("average" in line.lower() or "avg" in line.lower()):
            header = line
            continue
        match = re.match(
            r"^\s*(\d+)\s+(\d+)\s+(" + _NUMBER_RE.pattern + r")\s+(" + _NUMBER_RE.pattern + r")(?:\s+.*)?$",
            line,
        )
        if not match:
            continue
        factor = _rdma_unit_factor(header)
        peak = float(match.group(3)) * factor
        average = float(match.group(4)) * factor
        reports.append(
            {
                "bytes": int(match.group(1)),
                "iterations": int(match.group(2)),
                "peak_gbps": peak,
                "avg_gbps": average,
            }
        )
    return reports


def _write_lease(run_dir: str, token: str, lease_seconds: float) -> None:
    _atomic_json(
        os.path.join(run_dir, _LEASE_NAME),
        {"token": token, "expires_at": time.time() + float(lease_seconds), "updated_at": _utc_now()},
    )


def _validate_identity_request(req: Dict[str, Any]) -> Tuple[str, str]:
    if not isinstance(req, dict):
        raise ValueError("request must be a JSON object")
    run_dir = req.get("run_dir")
    token = req.get("token")
    if not isinstance(run_dir, str) or not os.path.isabs(run_dir):
        raise ValueError("run_dir must be an absolute path")
    if not isinstance(token, str) or not token:
        raise ValueError("token must be a non-empty string")
    return os.path.abspath(run_dir), token


def _normalize_jobs(jobs: Any) -> List[Dict[str, Any]]:
    if not isinstance(jobs, list) or not jobs:
        raise ValueError("jobs must be a non-empty list")
    normalized: List[Dict[str, Any]] = []
    seen = set()
    for item in jobs:
        if not isinstance(item, dict):
            raise ValueError("each job must be an object")
        job_id = item.get("id")
        argv = item.get("argv")
        kind = item.get("kind")
        iface = item.get("iface", "")
        duration = item.get("duration_seconds")
        if not isinstance(job_id, str) or not _JOB_ID_RE.match(job_id) or job_id in (".", ".."):
            raise ValueError("job id must contain only letters, digits, dot, underscore, or hyphen")
        if job_id in seen:
            raise ValueError("job ids must be unique")
        seen.add(job_id)
        if not isinstance(argv, list) or not argv or any(not isinstance(arg, (str, int, float)) for arg in argv):
            raise ValueError("job argv must be a non-empty list of strings")
        if kind not in ("iperf", "rdma", "listener"):
            raise ValueError("job kind must be iperf, rdma, or listener")
        try:
            seconds = float(duration)
        except (TypeError, ValueError):
            raise ValueError("duration_seconds must be a positive number")
        if seconds <= 0:
            raise ValueError("duration_seconds must be a positive number")
        normalized.append(
            {
                "id": job_id,
                "argv": [str(arg) for arg in argv],
                "kind": kind,
                "iface": str(iface),
                "duration_seconds": seconds,
                "threshold_gbps": float(item["threshold_gbps"]) if item.get("threshold_gbps") is not None else None,
                "max_log_bytes": int(item.get("max_log_bytes",256*1024*1024)),
                "max_report_gap_seconds": float(item.get("max_report_gap_seconds",15)),
            }
        )
    return normalized


def _public_state(run_dir: str, state: Dict[str, Any], worker_alive: bool) -> Dict[str, Any]:
    result = copy.deepcopy(state)
    result["ok"] = True
    result["worker_alive"] = bool(worker_alive)
    for job in result.get("jobs", []):
        log_name = job.get("log")
        job["log_tail"] = _tail(os.path.join(run_dir, log_name)) if log_name else ""
    return result


def _worker_alive(state: Dict[str, Any]) -> bool:
    record = state.get("worker") or {}
    return _record_matches(record)

def _recover_orphaned_jobs(state):
    recovered=[]
    for job in state.get('jobs',[]):
        if job.get('start_ticks') is None or job.get('pgid') is None:continue
        if _record_matches(job):
            _signal_owned(job,signal.SIGTERM);recovered.append(job)
    if recovered:
        time.sleep(.2)
        for job in recovered:
            if _record_matches(job):_signal_owned(job,getattr(signal,'SIGKILL',signal.SIGTERM))
            job['phase']='INTERRUPTED';job['reason']='Recovered owned child after worker exit'
    return [job.get('id') for job in recovered]


def start(req: Dict[str, Any]) -> Dict[str, Any]:
    """Start a detached worker and its owned traffic processes."""
    try:
        run_dir, token = _validate_identity_request(req)
        jobs = _normalize_jobs(req.get("jobs"))
        lease_seconds = float(req.get("lease_seconds", 60))
        if lease_seconds <= 0:
            raise ValueError("lease_seconds must be positive")
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}

    try:
        os.makedirs(run_dir, exist_ok=True)
        lock_path = os.path.join(run_dir, ".traffic-launch.lock")
        lock_fd = os.open(lock_path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    except FileExistsError:
        existing = _read_json(os.path.join(run_dir, _STATE_NAME))
        if existing and existing.get("token") == token and _worker_alive(existing):
            return _public_state(run_dir, existing, True)
        return {"ok": False, "error": "another traffic start is in progress", "state": existing}
    except OSError as exc:
        return {"ok": False, "error": str(exc)}

    try:
        os.write(lock_fd, str(os.getpid()).encode("ascii"))
        os.close(lock_fd)
        state_path = os.path.join(run_dir, _STATE_NAME)
        existing = _read_json(state_path)
        if existing is not None:
            if existing.get("token") == token and _worker_alive(existing):
                return _public_state(run_dir, existing, True)
            return {"ok": False, "error": "run_dir already contains traffic state", "state": existing}

        initial_jobs = []
        for spec in jobs:
            initial_jobs.append(
                {
                    "id": spec["id"],
                    "kind": spec["kind"],
                    "iface": spec["iface"],
                    "argv": _safe_argv(spec["argv"]),
                    "duration_seconds": spec["duration_seconds"],
                    "threshold_gbps": spec.get("threshold_gbps"),
                    "phase": "STARTING",
                    "pid": None,
                    "start_ticks": None,
                    "pgid": None,
                    "exit_code": None,
                    "reason": None,
                    "elapsed_seconds": 0.0,
                    "measured_seconds": 0.0,
                    "current_gbps": None,
                    "samples": [],
                    "log": spec["id"] + ".log",
                    "started_at": None,
                }
            )
        state = {
            "token": token,
            "phase": "STARTING",
            "reason": None,
            "created_at": _utc_now(),
            "updated_at": _utc_now(),
            "worker": None,
            "jobs": initial_jobs,
        }
        _atomic_json(state_path, state)
        _write_lease(run_dir, token, lease_seconds)
        worker_log = open(os.path.join(run_dir, "worker.log"), "ab", buffering=0)
        script_path = os.path.abspath(__file__)
        command = [sys.executable, "-u", script_path, "--worker", run_dir, token]
        try:
            process = subprocess.Popen(
                command,
                stdin=subprocess.PIPE,
                stdout=worker_log,
                stderr=subprocess.STDOUT,
                close_fds=True,
                **_new_process_group_kwargs()
            )
            process.stdin.write(json.dumps(jobs, ensure_ascii=False).encode("utf-8"))
            process.stdin.close()
        finally:
            worker_log.close()
        identity = _proc_identity(process.pid) or {"start_ticks": None, "pgid": None}
        state["worker"] = {
            "pid": int(process.pid),
            "start_ticks": identity.get("start_ticks"),
            "pgid": identity.get("pgid"),
        }
        state["updated_at"] = _utc_now()
        _atomic_json(state_path, state)
        _atomic_json(
            os.path.join(run_dir, _WORKER_READY_NAME),
            {"token": token, "pid": int(process.pid), "start_ticks": identity.get("start_ticks"), "pgid": identity.get("pgid")},
        )
        return _public_state(run_dir, state, _record_matches(state["worker"]))
    except Exception as exc:
        state = _read_json(os.path.join(run_dir, _STATE_NAME))
        if state is not None:
            state["phase"] = "FAILED"
            state["reason"] = "worker_start_failed: {}".format(exc)
            state["updated_at"] = _utc_now()
            _atomic_json(os.path.join(run_dir, _STATE_NAME), state)
        return {"ok": False, "error": "worker_start_failed: {}".format(exc), "state": state}
    finally:
        try:
            os.unlink(lock_path)
        except OSError:
            pass


def status(req: Dict[str, Any]) -> Dict[str, Any]:
    """Read persisted job state; optionally refresh the controller lease."""
    try:
        run_dir, token = _validate_identity_request(req)
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}
    state_path = os.path.join(run_dir, _STATE_NAME)
    state = _read_json(state_path)
    if state is None:
        return {"ok": False, "error": "traffic state not found"}
    if state.get("token") != token:
        return {"ok": False, "error": "token does not match traffic state"}
    alive = _worker_alive(state)
    if alive and req.get("refresh_lease") is True:
        try:
            _write_lease(run_dir, token, float(req.get("lease_seconds", 60)))
        except (OSError, TypeError, ValueError) as exc:
            return {"ok": False, "error": "lease refresh failed: {}".format(exc), "state": state}
    elif not alive and state.get("phase") in ("STARTING", "RUNNING"):
        # A worker that exited without a final atomic write is an interrupted run.
        state["phase"] = "INTERRUPTED"
        state["reason"] = state.get("reason") or "worker exited before recording a terminal state"
        state["updated_at"] = _utc_now()
        state['orphan_recovery']=_recover_orphaned_jobs(state)
        _atomic_json(state_path, state)
    return _public_state(run_dir, state, alive)


def stop(req: Dict[str, Any]) -> Dict[str, Any]:
    """Request an orderly stop, then signal only the verified owned worker if needed."""
    try:
        run_dir, token = _validate_identity_request(req)
    except (ValueError, TypeError) as exc:
        return {"ok": False, "error": str(exc)}
    state_path = os.path.join(run_dir, _STATE_NAME)
    state = _read_json(state_path)
    if state is None:
        return {"ok": False, "error": "traffic state not found"}
    if state.get("token") != token:
        return {"ok": False, "error": "token does not match traffic state"}
    if state.get("phase") not in ("STARTING", "RUNNING"):
        if not _worker_alive(state):
            state['orphan_recovery']=_recover_orphaned_jobs(state);_atomic_json(state_path,state)
        return _public_state(run_dir, state, _worker_alive(state))
    worker = state.get("worker") or {}
    alive = _record_matches(worker)
    if not alive:
        state["phase"] = "INTERRUPTED"
        state["reason"] = state.get("reason") or "worker identity no longer matches"
        state["updated_at"] = _utc_now()
        state['orphan_recovery']=_recover_orphaned_jobs(state)
        _atomic_json(state_path, state)
        return _public_state(run_dir, state, False)

    _atomic_json(os.path.join(run_dir, _STOP_NAME), {"token": token, "reason": "operator_stop", "requested_at": _utc_now()})
    deadline = time.time() + float(req.get("grace_seconds", 8))
    while time.time() < deadline:
        time.sleep(0.2)
        current = _read_json(state_path) or state
        if current.get("phase") not in ("STARTING", "RUNNING") or not _record_matches(worker):
            return _public_state(run_dir, current, _record_matches(worker))

    # The stop file gets first chance to let the worker clean its child process groups.
    _signal_owned(worker, signal.SIGTERM)
    deadline = time.time() + 2.0
    while time.time() < deadline:
        time.sleep(0.2)
        current = _read_json(state_path) or state
        if current.get("phase") not in ("STARTING", "RUNNING") or not _record_matches(worker):
            return _public_state(run_dir, current, _record_matches(worker))
    current = _read_json(state_path) or state
    current["phase"] = "INTERRUPTED"
    current["reason"] = "worker did not stop after verified termination request"
    current["updated_at"] = _utc_now()
    _atomic_json(state_path, current)
    return _public_state(run_dir, current, _record_matches(worker))


def _job_is_listener(spec: Dict[str, Any]) -> bool:
    if spec["kind"] == "listener":
        return True
    lowered = [str(arg).lower() for arg in spec["argv"]]
    return any(arg in ("-s", "--server", "--listen") for arg in lowered)


def _job_is_rdma_infinite(spec: Dict[str, Any]) -> bool:
    # Start the duration clock on the first actual RDMA report, excluding setup time.
    return spec["kind"] == "rdma"


def _read_increment(path: str, offset: int, pending: str) -> Tuple[int, str, List[str]]:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as stream:
            stream.seek(offset)
            data = pending + stream.read()
            new_offset = stream.tell()
    except OSError:
        return offset, pending, []
    chunks = data.splitlines(True)
    complete: List[str] = []
    new_pending = ""
    if chunks and not chunks[-1].endswith(("\n", "\r")):
        new_pending = chunks.pop()
    complete.extend(part.rstrip("\r\n") for part in chunks)
    return new_offset, new_pending, complete


def _signal_worker_job(runtime: Dict[str, Any], signum: int) -> bool:
    record = runtime.get("record") or {}
    return _signal_owned(record, signum)


def _update_samples(runtime: Dict[str, Any], new_lines: List[str], now: float) -> None:
    if runtime["spec"]["kind"] == "rdma":
        reports_in_poll=0
        for line in new_lines:
            if "bw" in line.lower() and ("average" in line.lower() or "avg" in line.lower()):
                runtime["rdma_header"] = line
                continue
            reports = parse_rdma_reports(runtime.get("rdma_header", "") + "\n" + line)
            for report in reports:
                reports_in_poll+=1
                if reports_in_poll>1:runtime['rdma_timing_ambiguous']=True
                previous_report=runtime.get('last_report_at')
                if previous_report is not None and now-previous_report>runtime['spec'].get('max_report_gap_seconds',15):runtime['rdma_report_gap']=True
                runtime['last_report_at']=now
                if runtime["first_report_at"] is None:
                    runtime["first_report_at"] = now
                measured = max(0.0, now - runtime["first_report_at"])
                previous = runtime["last_report_elapsed"]
                sample = {
                    "start_seconds": previous,
                    "end_seconds": measured,
                    "gbps": report["avg_gbps"],
                    "bytes": report["bytes"],
                    "iterations": report["iterations"],
                    "peak_gbps": report["peak_gbps"],
                    "avg_gbps": report["avg_gbps"],
                }
                _add_sample(runtime, sample)
                runtime["last_report_elapsed"] = measured
        return
    else:
        for line in new_lines:
            match = _INTERVAL_RE.search(line)
            parsed = parse_iperf_samples(line, runtime["spec"]["duration_seconds"])
            if not match or not parsed:
                continue
            start = float(match.group("start"))
            end = float(match.group("end"))
            key = (start, end)
            # Once a later interval begins, older intervals can no longer receive a [SUM] row.
            for old_key in list(runtime["iperf_buckets"]):
                if old_key != key and old_key[1] <= start + 1e-9:
                    _finalize_iperf_bucket(runtime, old_key)
            bucket = runtime["iperf_buckets"].setdefault(key, {"sum": None, "streams": {}})
            stream = match.group("stream").upper()
            if stream.startswith("SUM"):
                bucket["sum"] = parsed[0]["gbps"]
                _finalize_iperf_bucket(runtime, key)
            else:
                bucket["streams"][stream] = parsed[0]["gbps"]
            runtime["max_interval_end"] = max(runtime["max_interval_end"], end)


def _add_sample(runtime: Dict[str, Any], sample: Dict[str, Any]) -> None:
    samples = runtime["samples"]
    samples.append(sample)
    if len(samples) > 120:
        del samples[:-120]
    stats = runtime["sample_stats"]
    stats["sample_count"] += 1
    span = max(0.0, float(sample["end_seconds"]) - float(sample["start_seconds"]))
    rate = float(sample["gbps"])
    if span > 0:
        stats["weighted_sum_gbps_seconds"] += rate * span
        stats["total_sample_seconds"] += span
    if stats["minimum_gbps"] is None or rate < stats["minimum_gbps"]:
        stats["minimum_gbps"] = rate
    threshold = runtime["spec"].get("threshold_gbps")
    if threshold is not None and rate < threshold:
        stats["low_interval_count"] += 1
        stats["low_intervals"].append(sample)
        if len(stats["low_intervals"]) > 120:
            del stats["low_intervals"][:-120]
    runtime["current_gbps"] = rate


def _finalize_iperf_bucket(runtime: Dict[str, Any], key: Tuple[float, float]) -> None:
    bucket = runtime["iperf_buckets"].pop(key, None)
    if not bucket:
        return
    rate = bucket["sum"]
    if rate is None:
        rate = sum(bucket["streams"].values())
    if rate >= 0:
        _add_sample(runtime, {"start_seconds": key[0], "end_seconds": key[1], "gbps": rate})


def _finalize_all_iperf(runtime: Dict[str, Any]) -> None:
    for key in sorted(list(runtime["iperf_buckets"])):
        _finalize_iperf_bucket(runtime, key)


def _job_elapsed(runtime: Dict[str, Any], now: float) -> float:
    return max(0.0, now - runtime["launched_monotonic"])


def _job_measured(runtime: Dict[str, Any], now: float) -> float:
    if runtime["spec"]["kind"] == "rdma":
        return float(runtime.get('sample_stats',{}).get('total_sample_seconds',0))
    return float(runtime.get("sample_stats", {}).get("total_sample_seconds", 0.0))

def rdma_coverage_error(runtime,now):
    if runtime.get('rdma_timing_ambiguous'):return 'RDMA report timing ambiguous: batched output'
    if runtime.get('rdma_report_gap'):return 'RDMA report gap exceeded limit'
    last=runtime.get('last_report_at')
    if last is None or now-last>runtime['spec'].get('max_report_gap_seconds',15):return 'RDMA report stream is stale'
    stats=runtime.get('sample_stats',{})
    if stats.get('sample_count',0)<2 or stats.get('total_sample_seconds',0)<runtime['spec']['duration_seconds']-.25:return 'RDMA sample coverage is incomplete'
    return None


def _sync_job_state(runtime: Dict[str, Any], now: float) -> Dict[str, Any]:
    result = runtime["record"]
    result["elapsed_seconds"] = round(_job_elapsed(runtime, now), 3)
    result["measured_seconds"] = round(_job_measured(runtime, now), 3)
    result["samples"] = runtime.get("samples", [])
    result["current_gbps"] = runtime.get("current_gbps")
    result["stats"] = runtime.get("sample_stats", {})
    result["statistics"] = result["stats"]
    result["low_interval_count"] = result["stats"].get("low_interval_count", 0)
    result["low_intervals"] = result["stats"].get("low_intervals", [])
    result["sample_count"] = result["stats"].get("sample_count", 0)
    result["weighted_mean_gbps"] = (
        result["stats"].get("weighted_sum_gbps_seconds", 0.0) / result["stats"].get("total_sample_seconds", 1.0)
        if result["stats"].get("total_sample_seconds", 0.0) > 0 else None
    )
    return result


def _store_worker_state(run_dir: str, state: Dict[str, Any], runtimes: List[Dict[str, Any]], now: float) -> None:
    state["jobs"] = [_sync_job_state(runtime, now) for runtime in runtimes]
    state["updated_at"] = _utc_now()
    _atomic_json(os.path.join(run_dir, _STATE_NAME), state)


def _worker_main(run_dir: str, token: str) -> int:
    try:
        raw_jobs = json.loads(sys.stdin.read())
    except (ValueError, OSError):
        return 2
    ready_path = os.path.join(run_dir, _WORKER_READY_NAME)
    handshake = None
    for _ in range(100):
        handshake = _read_json(ready_path)
        if handshake and handshake.get("token") == token:
            break
        time.sleep(0.05)
    if not handshake:
        return 2

    state_path = os.path.join(run_dir, _STATE_NAME)
    state = _read_json(state_path)
    if not state or state.get("token") != token:
        return 2
    worker_identity = _proc_identity(os.getpid()) or {}
    state["worker"] = {
        "pid": os.getpid(),
        "start_ticks": worker_identity.get("start_ticks"),
        "pgid": worker_identity.get("pgid"),
    }
    state["phase"] = "RUNNING"
    state["updated_at"] = _utc_now()
    _atomic_json(state_path, state)

    stop_state = {"reason": None}

    def _handle_signal(signum: int, frame: Any) -> None:
        if stop_state["reason"] is None:
            stop_state["reason"] = "worker_signal_{}".format(signum)

    for sig in (signal.SIGTERM, signal.SIGINT):
        try:
            signal.signal(sig, _handle_signal)
        except (ValueError, OSError):
            pass

    specs = _normalize_jobs(raw_jobs)
    runtimes: List[Dict[str, Any]] = []
    for spec in specs:
        record = next(job for job in state["jobs"] if job["id"] == spec["id"])
        log_path = os.path.join(run_dir, record["log"])
        runtime: Dict[str, Any] = {
            "spec": spec,
            "record": record,
            "log_path": log_path,
            "log_file": None,
            "proc": None,
            "launched_monotonic": time.monotonic(),
            "launched_wall": _utc_now(),
            "log_offset": 0,
            "pending": "",
            "samples": [],
            "sample_stats": {
                "weighted_sum_gbps_seconds": 0.0,
                "total_sample_seconds": 0.0,
                "minimum_gbps": None,
                "sample_count": 0,
                "low_interval_count": 0,
                "low_intervals": [],
            },
            "iperf_buckets": {},
            "max_interval_end": 0.0,
            "current_gbps": None,
            "iperf_text": "",
            "rdma_text": "",
            "rdma_report_count": 0,
            "first_report_at": None,
            "last_report_elapsed": 0.0,
            "planned_stop": None,
            "planned_signal_at": None,
            "force_term_at": None,
            "force_kill_at": None,
            "manual_stop": False,
            "launch_error": None,
        }
        try:
            runtime["log_file"] = open(log_path, "ab", buffering=0)
            process = subprocess.Popen(
                spec["argv"],
                stdin=subprocess.DEVNULL,
                stdout=runtime["log_file"],
                stderr=subprocess.STDOUT,
                close_fds=True,
                **_new_process_group_kwargs()
            )
            runtime["proc"] = process
            identity = _proc_identity(process.pid) or {"start_ticks": None, "pgid": None}
            runtime["record"].update(
                {
                    "phase": "RUNNING",
                    "pid": int(process.pid),
                    "start_ticks": identity.get("start_ticks"),
                    "pgid": identity.get("pgid"),
                    "started_at": runtime["launched_wall"],
                    "reason": None,
                }
            )
            runtime["record"]["argv"] = _safe_argv(spec["argv"])
        except Exception as exc:
            runtime["launch_error"] = str(exc)
            runtime["record"].update({"phase": "FAILED", "exit_code": 127, "reason": "launch_failed: {}".format(exc)})
        runtimes.append(runtime)
    # Publish the complete process inventory once all requested jobs have launched.
    state["jobs"] = [runtime["record"] for runtime in runtimes]
    _store_worker_state(run_dir, state, runtimes, time.monotonic())
    last_state_write = time.monotonic()

    while True:
        now = time.monotonic()
        control = _read_json(os.path.join(run_dir, _STOP_NAME))
        if control and control.get("token") == token and not stop_state["reason"]:
            stop_state["reason"] = control.get("reason") or "operator_stop"
        lease = _read_json(os.path.join(run_dir, _LEASE_NAME))
        if (not lease or lease.get("token") != token or float(lease.get("expires_at", 0)) <= time.time()) and not stop_state["reason"]:
            stop_state["reason"] = "lease_expired"

        if stop_state["reason"]:
            for runtime in runtimes:
                proc = runtime.get("proc")
                if proc is not None and proc.poll() is None:
                    runtime["manual_stop"] = True
                    runtime["record"]["reason"] = stop_state["reason"]
                    _signal_worker_job(runtime, signal.SIGINT)
            _store_worker_state(run_dir, state, runtimes, now)
            grace_until = time.monotonic() + 2.0
            while time.monotonic() < grace_until and any(
                runtime.get("proc") is not None and runtime["proc"].poll() is None for runtime in runtimes
            ):
                time.sleep(0.1)
            for runtime in runtimes:
                proc = runtime.get("proc")
                if proc is not None and proc.poll() is None:
                    _signal_worker_job(runtime, signal.SIGTERM)
            grace_until = time.monotonic() + 2.0
            while time.monotonic() < grace_until and any(
                runtime.get("proc") is not None and runtime["proc"].poll() is None for runtime in runtimes
            ):
                time.sleep(0.1)
            for runtime in runtimes:
                proc = runtime.get("proc")
                if proc is not None and proc.poll() is None:
                    _signal_worker_job(runtime, getattr(signal, "SIGKILL", signal.SIGTERM))
            for runtime in runtimes:
                proc = runtime.get("proc")
                if proc is not None:
                    try:
                        proc.wait(timeout=1.0)
                    except subprocess.TimeoutExpired:
                        pass
                if runtime.get("log_file"):
                    runtime["log_file"].close()
                    runtime["log_file"] = None
                if runtime["record"].get("phase") == "RUNNING":
                    runtime["record"].update({"phase": "INTERRUPTED", "reason": stop_state["reason"]})
                    runtime["record"]["exit_code"] = proc.returncode if proc is not None else None
                if runtime.get("proc") is not None:
                    _drain_job_log(runtime, time.monotonic())
                    _finalize_all_iperf(runtime)
            state["phase"] = "INTERRUPTED"
            state["reason"] = stop_state["reason"]
            _store_worker_state(run_dir, state, runtimes, time.monotonic())
            break

        any_running = False
        for runtime in runtimes:
            proc = runtime.get("proc")
            if proc is None:
                continue
            _drain_job_log(runtime, now)
            if proc.poll() is None:
                any_running = True
                invalid=None
                if os.path.getsize(runtime['log_path'])>runtime['spec']['max_log_bytes']:invalid='Tool log size limit exceeded; raw log retained'
                if runtime['spec']['kind']=='rdma':
                    last=runtime.get('last_report_at')
                    if runtime.get('rdma_timing_ambiguous') or runtime.get('rdma_report_gap'):invalid=rdma_coverage_error(runtime,now)
                    elif last is not None and now-last>runtime['spec']['max_report_gap_seconds']:invalid='RDMA report stream is stale'
                if invalid and not runtime.get('measurement_error'):
                    runtime['measurement_error']=invalid;_signal_worker_job(runtime,signal.SIGTERM)
                    runtime['planned_stop']='measurement_failure';runtime['planned_signal_at']=now
                if runtime["planned_stop"] is None:
                    elapsed = _job_elapsed(runtime, now)
                    spec = runtime["spec"]
                    planned = False
                    if _job_is_listener(spec) and elapsed >= spec["duration_seconds"]:
                        planned = True
                    elif _job_is_rdma_infinite(spec) and runtime["first_report_at"] is not None:
                        if rdma_coverage_error(runtime,now) is None:
                            planned = True
                    if planned:
                        runtime["planned_stop"] = "duration_elapsed"
                        runtime["planned_signal_at"] = now
                        runtime["record"]["reason"] = "planned duration reached"
                        _signal_worker_job(runtime, signal.SIGINT)
                elif runtime["planned_signal_at"] is not None and now - runtime["planned_signal_at"] >= 5.0:
                    if runtime["force_term_at"] is None:
                        runtime["force_term_at"] = now
                        runtime["record"]["reason"] = "did not exit after planned SIGINT"
                        _signal_worker_job(runtime, signal.SIGTERM)
                    elif runtime["force_kill_at"] is None and now - runtime["force_term_at"] >= 2.0:
                        runtime["force_kill_at"] = now
                        _signal_worker_job(runtime, getattr(signal, "SIGKILL", signal.SIGTERM))
            else:
                _finalize_all_iperf(runtime)
                runtime["record"]["exit_code"] = proc.returncode
                runtime["record"]["elapsed_seconds"] = round(_job_elapsed(runtime, now), 3)
                runtime["record"]["measured_seconds"] = round(_job_measured(runtime, now), 3)
                if runtime.get('measurement_error'):
                    runtime['record']['phase']='FAILED';runtime['record']['reason']=runtime['measurement_error']
                elif runtime["planned_stop"]:
                    if proc.returncode in (0, -getattr(signal, "SIGINT", 2), 128 + getattr(signal, "SIGINT", 2), 1):
                        runtime["record"]["phase"] = "COMPLETED"
                        runtime["record"]["reason"] = "planned duration complete"
                    else:
                        runtime["record"]["phase"] = "FAILED"
                        runtime["record"]["reason"] = "nonzero exit after planned stop"
                elif proc.returncode == 0:
                    duration = float(runtime["spec"]["duration_seconds"])
                    # Printed interval timestamps are rounded; never waive a percentage of a long run.
                    tolerance = 0.25
                    if runtime["spec"]["kind"] in ("iperf", "rdma") and (
                        runtime["sample_stats"]["sample_count"] == 0
                        or runtime["record"]["measured_seconds"] < duration - tolerance
                    ):
                        runtime["record"]["phase"] = "FAILED"
                        runtime["record"]["reason"] = "exited before requested duration or valid samples"
                    else:
                        runtime["record"]["phase"] = "COMPLETED"
                        runtime["record"]["reason"] = None
                else:
                    runtime["record"]["phase"] = "FAILED"
                    runtime["record"]["reason"] = "process exited nonzero"
                if runtime.get("log_file"):
                    runtime["log_file"].close()
                    runtime["log_file"] = None
        if not any_running:
            break
        if now - last_state_write >= 1.0:
            _store_worker_state(run_dir, state, runtimes, now)
            last_state_write = now
        time.sleep(0.25)

    for runtime in runtimes:
        if runtime.get("proc") is not None and runtime.get("log_file"):
            runtime["log_file"].close()
            runtime["log_file"] = None
    if not stop_state["reason"]:
        if any(runtime["record"].get("phase") == "FAILED" for runtime in runtimes):
            state["phase"] = "FAILED"
            state["reason"] = "one or more traffic jobs failed"
        else:
            state["phase"] = "COMPLETED"
            state["reason"] = None
    _store_worker_state(run_dir, state, runtimes, time.monotonic())
    return 0


def _drain_job_log(runtime: Dict[str, Any], now: float) -> None:
    runtime["log_offset"], runtime["pending"], lines = _read_increment(
        runtime["log_path"], runtime["log_offset"], runtime["pending"]
    )
    _update_samples(runtime, lines, now)


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "--worker":
        try:
            worker_rc = _worker_main(os.path.abspath(sys.argv[2]), sys.argv[3])
        except Exception as exc:
            try:
                state_path = os.path.join(os.path.abspath(sys.argv[2]), _STATE_NAME)
                state = _read_json(state_path) or {}
                state["phase"] = "FAILED"
                state["reason"] = "worker_exception: {}".format(exc)
                state["updated_at"] = _utc_now()
                _atomic_json(state_path, state)
            except Exception:
                pass
            raise
        sys.exit(worker_rc)
    sys.exit("traffic.py is a library; use start/status/stop or --worker")
