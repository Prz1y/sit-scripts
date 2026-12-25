#!/usr/bin/env python3
"""Supervise one Hygon Memory AVL pressure run and retain raw evidence."""

import argparse
from collections import Counter
from datetime import datetime, timedelta, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import time

KIT = Path(__file__).resolve().parent
FORMAL_SECONDS = 48 * 60 * 60
SMOKE_SECONDS = 12
SGT = timezone(timedelta(hours=8))
DIMM_PART = "CXMR4E832R8AS-CB1C"
DMI = Path("/sys/class/dmi/id")
BOOT_ID = Path("/proc/sys/kernel/random/boot_id")
MEM_READY = re.compile(rb"Loop\s+1\s*:")
MEM_GOT = re.compile(rb"got\s+(\d+)MB\b")
SAT_COUNTDOWN = re.compile(rb"Log:\s*Seconds remaining:\s*(\d+)", re.I)
SAT_RUNTIME = re.compile(rb"Stats:\s*Completed:.*?\bin\s+(\d+(?:\.\d+)?)s\b")
SAT_PASS = re.compile(rb"Status:\s*PASS\b")
MEM_FAILURE = re.compile(rb"\b(?:FAILURE|FAIL):", re.I)
TEST_PROCESS = re.compile(
    r"^(?:stressapptest|memtester|eccmem|fio|lat_mem_rd|mlc|iperf3?|netperf|"
    r"stress-ng|stress|powercycle|MarginTest|opencc-.+|gcc-multi)$", re.I
)
ECC_LOG = re.compile(
    r"hardware error|machine check|memory error|memory failure|uncorrectable|"
    r"corrected error|\b(?:ECC|EDAC|UE|CE)\b",
    re.I,
)


def now():
    return datetime.now(SGT)


def read_command(*args):
    return subprocess.check_output(args, text=True, timeout=25)


def save_json(path, record):
    pending = path.with_suffix(".tmp")
    pending.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    pending.replace(path)


def write_command(path, args):
    with path.open("xb") as log:
        subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, timeout=30, check=True)


def physical_cpus():
    cpus = {}
    allowed = os.sched_getaffinity(0)
    for line in read_command("lscpu", "--online", "--parse=CPU,CORE,SOCKET,NODE").splitlines():
        if line.startswith("#"):
            continue
        cpu, core, socket, node = map(int, line.split(","))
        if cpu in allowed:
            cpus.setdefault((socket, core), (cpu, node))
    if not cpus:
        raise RuntimeError("No usable online physical cores")
    return list(cpus.values())


def available_mib():
    match = re.search(r"^MemAvailable:\s+(\d+)\s+kB", Path("/proc/meminfo").read_text(), re.M)
    if not match:
        raise RuntimeError("Cannot read MemAvailable")
    return int(match[1]) // 1024


def launch(argv, log):
    with log.open("xb", buffering=0) as output:
        return subprocess.Popen(argv, stdout=output, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)


def stop(processes):
    for process in processes:
        if process.poll() is None:
            process.terminate()
    deadline = time.monotonic() + 8
    for process in processes:
        try:
            process.wait(timeout=max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()


def interrupt(signum, _frame):
    raise InterruptedError(f"Received {signal.Signals(signum).name}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("case", choices=("stressapptest", "memtester"))
    parser.add_argument("mode", choices=("smoke", "formal"))
    parser.add_argument("expected_serial")
    parser.add_argument("result_dir", type=Path)
    options = parser.parse_args()

    os.environ["LC_ALL"] = "C"
    run = options.result_dir
    run.mkdir(parents=True, exist_ok=False)
    status_file = run / "status.json"
    smoke = options.mode == "smoke"
    seconds = SMOKE_SECONDS if smoke else FORMAL_SECONDS
    status = {
        "case": options.case,
        "mode": options.mode,
        "host": os.uname().nodename,
        "serial": (DMI / "product_serial").read_text().strip(),
        "product": (DMI / "product_name").read_text().strip(),
        "kernel": os.uname().release,
        "boot_id": BOOT_ID.read_text().strip(),
        "requested_seconds": seconds,
        "started_sgt": now().isoformat(),
        "bios_setup": "Tightened memory profile was confirmed by the user before launch.",
        "required_mca_threshold": 1,
        "state": "PRECHECK",
    }
    save_json(status_file, status)
    processes = []
    watcher = None
    lock = (KIT / ".avl-pressure.lock").open("a")
    owned = False
    completed = False
    result = 1
    for sig in (signal.SIGHUP, signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, interrupt)

    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if status["serial"] != options.expected_serial:
            raise RuntimeError("Target serial mismatch")
        if status["kernel"] != "5.15.0-25-generic":
            raise RuntimeError("Target kernel does not match the AVL environment")
        running = [line for line in read_command("ps", "-e", "-o", "comm=").splitlines()
                   if TEST_PROCESS.fullmatch(line.strip())]
        if running:
            raise RuntimeError(f"Active test processes: {running}")

        dmi = read_command("dmidecode", "-t", "17")
        (run / "dmidecode-memory.txt").write_text(dmi, encoding="utf-8")
        parts = re.findall(r"(?m)^\s+Part Number:\s*(.+?)\s*$", dmi)
        if sum(part.strip() == DIMM_PART for part in parts) != 24:
            raise RuntimeError("Expected 24 target DIMMs")
        write_command(run / "dmesg_before.log", ["dmesg", "--color=never", "--time-format=iso"])
        owned = True

        all_cpus = physical_cpus()
        available = available_mib()
        if options.case == "stressapptest":
            memory_mib = min(2048, available // 4) if smoke else available * 90 // 100
            thread_count = min(12, len(all_cpus)) if smoke else len(all_cpus)
            commands = [["stdbuf", "-oL", "-eL", str(KIT / "bin/stressapptest"),
                         "-M", str(memory_mib), "-s", str(seconds), "-m", str(thread_count), "-W"]]
            logs = [run / "stressapptest.log"]
            status["memory_threads"] = thread_count
        else:
            cpus = list({node: cpu for cpu, node in reversed(all_cpus)}.values()) if smoke else [cpu for cpu, _ in all_cpus]
            per_worker_mib = 64 if smoke else (available * 90 // 100) // len(cpus)
            memory_mib = per_worker_mib * len(cpus)
            commands = [["taskset", "-c", str(cpu), "stdbuf", "-oL", "-eL",
                         str(KIT / "bin/memtester"), f"{per_worker_mib}M", "0"] for cpu in cpus]
            logs = [run / f"memtester_cpu{cpu:03d}.log" for cpu in cpus]
            status["mib_per_worker"] = per_worker_mib
            status["workers_by_numa_node"] = dict(Counter(node for cpu, node in all_cpus if cpu in cpus))

        status.update(mem_available_mib=available, requested_memory_mib=memory_mib,
                      physical_cores=len(all_cpus), tool_processes=len(commands), commands=commands)
        save_json(run / "invocation.json", status)
        watcher = launch(["dmesg", "--follow-new", "--color=never", "--time-format=iso"], run / "dmesg_window.log")
        # Ensure the kernel log reader has acquired its file before starting pressure.
        time.sleep(0.25)
        if watcher.poll() is not None:
            raise RuntimeError(f"dmesg reader exited at startup (rc={watcher.returncode})")

        launched_at = time.monotonic()
        status["tool_launch_sgt"] = now().isoformat()
        for argv, log in zip(commands, logs):
            processes.append(launch(argv, log))
        status.update(state="STARTING", pids=[p.pid for p in processes], dmesg_pid=watcher.pid, ready_processes=0)
        save_json(status_file, status)

        pressure_at = None
        last_update = 0.0
        pending = set(range(len(processes)))
        while True:
            clock = time.monotonic()
            exits = [p.poll() for p in processes]
            if options.case == "stressapptest":
                if exits[0] is not None:
                    status["tool_rc"] = exits[0]
                    elapsed = clock - launched_at
                    full_log = logs[0].read_bytes()
                    measurement = SAT_RUNTIME.search(full_log)
                    reported_seconds = float(measurement[1]) if measurement else None
                    status["tool_reported_seconds"] = reported_seconds
                    if (exits[0] != 0 or not SAT_PASS.search(full_log)
                            or reported_seconds is None or reported_seconds < seconds):
                        raise RuntimeError(f"StressAppTest did not complete its requested run (rc={exits[0]}, elapsed={elapsed:.1f}s)")
                    completed = True
                    break
            elif any(code is not None for code in exits):
                raise RuntimeError(f"Memtester worker exited early: {[(p.pid, rc) for p, rc in zip(processes, exits) if rc is not None]}")

            if pending:
                elapsed_before_check = 0
                for index in list(pending):
                    with logs[index].open("rb") as log:
                        text = log.read(8192)
                    if options.case == "stressapptest":
                        countdown = SAT_COUNTDOWN.search(text)
                        ready = bool(countdown and 0 <= int(countdown[1]) < seconds)
                        if ready:
                            elapsed_before_check = seconds - int(countdown[1])
                    else:
                        amount = MEM_GOT.search(text)
                        ready = bool(amount and int(amount[1]) == per_worker_mib and b"locked." in text
                                     and MEM_READY.search(text))
                    if ready:
                        pending.remove(index)
                if not pending:
                    pressure_at = clock - elapsed_before_check
                    start = now() - timedelta(seconds=elapsed_before_check)
                    status.update(state="RUNNING", pressure_start_sgt=start.isoformat(),
                                  estimated_end_sgt=(start + timedelta(seconds=seconds)).isoformat())
                    last_update = 0.0
                elif clock - launched_at > (180 if smoke else 1800):
                    raise RuntimeError(f"Only {len(processes) - len(pending)}/{len(processes)} pressure processes started testing")
            elif options.case == "memtester" and clock - pressure_at >= seconds:
                completed = True
                break

            if clock - last_update >= (2 if pending else 30):
                status.update(ready_processes=len(processes) - len(pending),
                              alive_processes=sum(rc is None for rc in exits), updated_sgt=now().isoformat(),
                              elapsed_pressure_seconds=round(clock - pressure_at, 1) if pressure_at is not None else 0)
                save_json(status_file, status)
                last_update = clock
            time.sleep(1 if pending or smoke else 5)

        measured_seconds = status.get("tool_reported_seconds") or round(clock - (pressure_at or launched_at), 1)
        if options.case == "memtester":
            stop(processes)
            failed = []
            for log in logs:
                with log.open("rb") as lines:
                    if any(MEM_FAILURE.search(line) for line in lines):
                        failed.append(log.name)
            status["tool_logs_with_errors"] = failed
            if failed:
                raise RuntimeError(f"Memtester reported failures in {len(failed)} worker logs")
        status.update(state="DURATION_COMPLETE", pressure_seconds=measured_seconds)
        result = 0
    except Exception as error:
        status.update(state="INTERRUPTED" if isinstance(error, InterruptedError) else "FAILED",
                      issue=f"{type(error).__name__}: {error}")
    finally:
        stop(processes)
        status["process_exit_codes"] = [p.returncode for p in processes]
        if watcher is not None:
            status["dmesg_reader_active_at_end"] = watcher.poll() is None
            stop([watcher])
        if owned:
            try:
                write_command(run / "dmesg_after.log", ["dmesg", "--color=never", "--time-format=iso"])
                with (run / "dmesg_window.log").open(encoding="utf-8", errors="replace") as lines:
                    matches = [line for line in lines if ECC_LOG.search(line)]
                (run / "dmesg_memory_candidates.log").write_text("".join(matches), encoding="utf-8")
            except (OSError, subprocess.SubprocessError) as error:
                status["evidence_issue"] = str(error)
                if result == 0:
                    result = 1
                    status["state"] = "EVIDENCE_INCOMPLETE"
        if watcher is not None and not status["dmesg_reader_active_at_end"] and result == 0:
            status["state"] = "EVIDENCE_INCOMPLETE"
            result = 1
        status.update(finished_sgt=now().isoformat(), observed_boot_id=BOOT_ID.read_text().strip(),
                      requested_duration_complete=completed, alive_processes=0)
        save_json(status_file, status)
        print(f"{status['state']}: {run}", flush=True)
        lock.close()
    return result


if __name__ == "__main__":
    raise SystemExit(main())
