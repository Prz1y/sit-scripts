#!/usr/bin/env python3
"""Run multiple bound iperf2 sessions across multi-IP pairs and emit aggregated [SUM] intervals."""
import argparse
import os
import re
import signal
import subprocess
import sys
import threading
import time

_INTERVAL_RE = re.compile(r"\[\s*(?P<stream>SUM|\d+)\s*\]\s+(?P<start>\d+(?:\.\d+)?)\s*-\s*(?P<end>\d+(?:\.\d+)?)\s+sec")
_RATE_RE = re.compile(r"(\d+(?:\.\d+)?)\s+([KMGTP]?)(bits|bytes)/sec", re.IGNORECASE)


def _to_gbps(val: float, prefix: str, unit: str) -> float:
    mult = {"": 1e-9, "k": 1e-6, "m": 1e-3, "g": 1.0, "t": 1e3}.get(prefix.lower(), 1e-9)
    if unit.lower() == "bytes":
        mult *= 8.0
    return val * mult


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--role", choices=("server", "client"), required=True)
    ap.add_argument("--iperf-bin", required=True)
    ap.add_argument("--pair", action="append", required=True, help="server_ip|client_ip|port")
    ap.add_argument("--window", default="512k")
    ap.add_argument("--duration", type=int, default=30)
    ap.add_argument("--streams-per-pair", type=int, default=1)
    ap.add_argument("--txstart-time", default=None)
    args = ap.parse_args()

    children = []
    lock = threading.Lock()
    buckets = {}
    emitted = set()
    n_pairs = len(args.pair)

    def terminate_all(*_):
        for p in children:
            if p.poll() is None:
                try:
                    p.terminate()
                except OSError:
                    pass
        deadline = time.monotonic() + 2.0
        for p in children:
            while p.poll() is None and time.monotonic() < deadline:
                time.sleep(0.05)
            if p.poll() is None:
                try:
                    p.kill()
                except OSError:
                    pass

    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda s, _f: (terminate_all(), sys.exit(128 + s)))

    def emit_bucket(key):
        if key in emitted:
            return
        vals = buckets.get(key, {})
        if not vals:
            return
        emitted.add(key)
        total_gbps = sum(vals.values())
        span = key[1] - key[0]
        gbytes = total_gbps * span / 8.0
        print(
            f"[SUM]  {key[0]:4.1f}-{key[1]:4.1f} sec  {gbytes:6.2f} GBytes  {total_gbps:6.2f} Gbits/sec",
            flush=True,
        )

    def reader(idx: int, proc: subprocess.Popen):
        assert proc.stdout is not None
        for line in proc.stdout:
            m = _INTERVAL_RE.search(line)
            if not m or re.search(r"\b(sender|receiver)\b", line, re.IGNORECASE):
                continue
            rm = list(_RATE_RE.finditer(line))
            if not rm:
                continue
            start, end = float(m.group("start")), float(m.group("end"))
            if end <= start:
                continue
            if args.duration and args.duration > 1.5 and start <= 0.1 and end >= args.duration * 0.90:
                continue
            stream = m.group("stream").upper()
            if args.streams_per_pair > 1 and not stream.startswith("SUM"):
                continue
            gbps = _to_gbps(float(rm[-1].group(1)), rm[-1].group(2), rm[-1].group(3))
            key = (round(start, 2), round(end, 2))
            with lock:
                b = buckets.setdefault(key, {})
                b[idx] = gbps
                if len(b) == n_pairs:
                    for old_k in sorted(list(buckets)):
                        if old_k[1] <= key[1] + 1e-6:
                            emit_bucket(old_k)

    threads = []
    for idx, spec in enumerate(args.pair):
        srv_ip, cli_ip, port = spec.split("|")
        if args.role == "server":
            argv = [args.iperf_bin, "-s", "-B", srv_ip, "-p", port, "-w", args.window, "-i", "2", "-f", "g"]
        else:
            argv = [
                args.iperf_bin, "-c", srv_ip, "-B", cli_ip, "-p", port,
                "-w", args.window, "-i", "2", "-t", str(args.duration),
                "-P", str(args.streams_per_pair), "-f", "g",
            ]
            if args.streams_per_pair > 1:
                argv.append("--sum-only")
            if args.txstart_time:
                argv += ["--txstart-time", str(args.txstart_time)]
        proc = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        children.append(proc)
        t = threading.Thread(target=reader, args=(idx, proc), daemon=True)
        t.start()
        threads.append(t)

    rcs = [p.wait() for p in children]
    for t in threads:
        t.join(timeout=2.0)
    with lock:
        for k in sorted(list(buckets)):
            emit_bucket(k)
    return 0 if all(rc == 0 for rc in rcs) else 1


if __name__ == "__main__":
    sys.exit(main())
