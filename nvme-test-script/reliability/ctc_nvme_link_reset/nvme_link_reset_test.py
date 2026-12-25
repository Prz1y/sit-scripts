#!/usr/bin/env python3
"""R123 slot-power runner, adapted from the existing NVMe power-cycle workflow.

The bounded slot-power implementation is reused from the project's v3.5.3
hotplug runner. Original scripts and the CTY reboot toolkit are not modified.
Only explicitly selected serials are eligible for device operations.
"""

import argparse
import dataclasses
import datetime as dt
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time


VERSION = "1.3"
BLOCK_SIZE = 128 * 1024
PATTERN = "0x5aa5c33c%o"
CUT_IO_ERRORS = {0, errno.EIO, errno.ENXIO, errno.ENODEV, errno.ENOSPC}
HERE = Path(__file__).resolve().parent


class TestError(RuntimeError):
    pass


class SetupError(TestError):
    pass


def validate_fio_exit(code, error, cut_window=False, owned_interrupt=False):
    if code == 0:
        return
    expected_cut = cut_window and error in (CUT_IO_ERRORS - {0}) and code in (CUT_IO_ERRORS | {1})
    # fio 3.29 sig_int() explicitly sets exit_value=128 (backend.c).
    signalled = cut_window and owned_interrupt and error in CUT_IO_ERRORS and code in (
        -signal.SIGINT, 128, 128 + signal.SIGINT)
    if not expected_cut and not signalled:
        raise TestError("Unexpected fio process exit=%s job_error=%s" % (code, error))


@dataclasses.dataclass(frozen=True)
class Target:
    serial: str
    device: str
    controller: str
    model: str
    bdf: str
    power: str
    size: int
    speed: str
    width: int


def read_json_output(path):
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    start = text.find("{")
    if start < 0:
        raise TestError("Missing fio JSON: " + str(path))
    data, end = json.JSONDecoder().raw_decode(text[start:])
    if text[start + end:].strip():
        raise TestError("Unexpected trailing fio output: " + str(path))
    return data


def validate_fio(data, phase, expected_size=0, cut_window=False):
    jobs = data.get("jobs", [])
    if len(jobs) != 1:
        raise TestError("Expected exactly one fio job in " + phase)
    job = jobs[0]
    error = int(job.get("error", -1))
    if error not in (CUT_IO_ERRORS if cut_window else {0}):
        raise TestError("fio %s error=%s" % (phase, error))
    opts = job.get("job options", {})
    tail = phase.endswith("_tail")
    base_phase = phase.removesuffix("_tail")
    expected = {"direct": "1", "ioengine": "libaio", "bs": "512" if tail else "128k",
                "iodepth": "128", "numjobs": "1", "verify": "pattern",
                "verify_pattern": PATTERN}
    for key, value in expected.items():
        if str(opts.get(key)) != value:
            raise TestError("fio %s option %s=%r, expected %r" %
                            (phase, key, opts.get(key), value))
    if base_phase == "mixed":
        if opts.get("rw") != "randrw" or str(opts.get("rwmixread")) != "70":
            raise TestError("Mixed job is not 70/30 random I/O")
        if str(opts.get("do_verify")) != "1" or str(opts.get("verify_backlog")) != "4096":
            raise TestError("Mixed job does not enable continuous verification")
    elif base_phase == "verify":
        if opts.get("rw") != ("read" if tail else "randread"):
            raise TestError("Recovery verification is not random read")
    elif opts.get("rw") != "write":
        raise TestError("Write phase has an unexpected fio direction")
    reads = int(job.get("read", {}).get("io_bytes", 0))
    writes = int(job.get("write", {}).get("io_bytes", 0))
    if base_phase == "mixed" and (reads <= 0 or writes <= 0):
        raise TestError("Mixed phase did not complete both reads and writes")
    if base_phase == "verify" and reads <= 0:
        raise TestError("Recovery verification completed no reads")
    if base_phase in ("fill1", "fill2", "write") and writes <= 0:
        raise TestError("Write phase completed no writes")
    if expected_size and writes < expected_size:
        raise TestError("Full-drive fill incomplete: %s < %s" % (writes, expected_size))
    return {"error": error, "read_bytes": reads, "write_bytes": writes}


def fio_options(target, phase, seconds, smoke=False):
    total = min(target.size, 64 * 1024 * 1024) if smoke else target.size
    aligned = total // BLOCK_SIZE * BLOCK_SIZE
    tail = phase.endswith("_tail")
    phase = phase.removesuffix("_tail")
    size = total - aligned if tail else aligned
    if size <= 0:
        raise ValueError("No I/O range for this phase")
    opts = ["--name=r123_" + target.serial, "--filename=" + target.device,
            "--ioengine=libaio", "--direct=1", "--bs=" + ("512" if tail else "128k"), "--iodepth=128",
            "--numjobs=1", "--size=" + str(size), "--verify=pattern",
            "--verify_pattern=" + PATTERN, "--verify_fatal=1", "--verify_dump=1",
            "--verify_state_save=0", "--group_reporting", "--exitall_on_error=1"]
    if tail:
        opts += ["--offset=" + str(aligned)]
    if phase in ("fill1", "fill2"):
        opts += ["--rw=write", "--do_verify=0", "--end_fsync=1"]
    elif phase == "mixed":
        opts += ["--rw=randrw", "--rwmixread=70", "--do_verify=1",
                 "--verify_backlog=4096", "--verify_backlog_batch=4096",
                 "--time_based=1", "--runtime=86400", "--randrepeat=0"]
    elif phase == "verify":
        opts += ["--rw=" + ("read" if tail else "randread"), "--do_verify=1"]
        if not tail:
            opts += ["--time_based=1", "--runtime=" + str(seconds)]
    elif phase == "write":
        opts += ["--rw=write", "--do_verify=0", "--time_based=1",
                 "--runtime=" + str(seconds), "--end_fsync=1"]
    else:
        raise ValueError(phase)
    return opts


class Runner:
    def __init__(self, args):
        self.args = args
        self.output = Path(args.output).resolve()
        self.output.mkdir(parents=True, exist_ok=True)
        stamp = dt.datetime.now().astimezone().strftime("%Y%m%d_%H%M%S_%f")
        self.attempt = self.output / ("dryrun_" if not args.execute else "attempt_")
        self.attempt = self.attempt.with_name(self.attempt.name + stamp)
        self.attempt.mkdir(exist_ok=False)
        self.command_number = 0
        self.processes = {}
        self.off_targets = {}
        self.power_timeouts = set()
        self.in_power = False
        self.stop_requested = False
        self.targets = []
        self.boot_id = ""
        self.completed = 0
        self.locks = []
        self.baseline_smart = {}
        self.review_notes = []
        self.network_workloads = []
        self.interrupted_fio_pids = set()

    def event(self, name, **values):
        row = {"time": dt.datetime.now().astimezone().isoformat(),
               "event": name, **values}
        line = json.dumps(row, ensure_ascii=False)
        with (self.output / "events.jsonl").open("a", encoding="utf-8") as handle:
            handle.write(line + "\n")
        print(line, flush=True)

    def command(self, argv, label, timeout=45, required=True, ack_path=None, on_ack=None):
        self.command_number += 1
        prefix = self.attempt / ("cmd_%05d_%s" % (self.command_number, label))
        started = dt.datetime.now().astimezone().isoformat()
        ack_called = False
        def check_ack():
            nonlocal ack_called
            if ack_called or on_ack is None or ack_path is None:
                return
            try:
                acknowledged = 'WriteExit=0' in Path(ack_path).read_text()
            except FileNotFoundError:
                acknowledged = False
            if acknowledged:
                ack_called = True
                on_ack()
        try:
            if on_ack is None:
                result = subprocess.run(argv, capture_output=True, text=True,
                                        errors="replace", timeout=timeout,
                                        start_new_session=True)
                code, out, err = result.returncode, result.stdout, result.stderr
            else:
                process = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                           text=True, errors="replace", start_new_session=True)
                deadline = time.monotonic() + timeout
                while process.poll() is None and time.monotonic() < deadline:
                    check_ack()
                    time.sleep(0.01)
                check_ack()
                try:
                    out, err = process.communicate(timeout=max(0.1, deadline - time.monotonic()))
                    code = process.returncode
                except subprocess.TimeoutExpired:
                    process.kill()
                    out, err = process.communicate()
                    code = 124
        except subprocess.TimeoutExpired as exc:
            code = 124
            out = exc.stdout or b""
            err = exc.stderr or b""
            if isinstance(out, bytes):
                out = out.decode("utf-8", "replace")
            if isinstance(err, bytes):
                err = err.decode("utf-8", "replace")
        prefix.with_suffix(".stdout").write_text(out, encoding="utf-8")
        prefix.with_suffix(".stderr").write_text(err, encoding="utf-8")
        prefix.with_suffix(".json").write_text(json.dumps({
            "argv": argv, "started": started, "exit_code": code,
            "ack_callback_called": ack_called,
            "finished": dt.datetime.now().astimezone().isoformat()}, indent=2),
            encoding="utf-8")
        if required and code:
            raise SetupError("%s returned %s; see %s" % (label, code, prefix))
        return code, out, err

    def inventory(self):
        targets = []
        for path in sorted(Path("/sys/class/nvme").glob("nvme*")):
            if not re.fullmatch(r"nvme\d+", path.name):
                continue
            serial = (path / "serial").read_text().strip()
            if serial not in self.args.serials:
                continue
            model = (path / "model").read_text().strip()
            if model != self.args.expect_model:
                raise SetupError("Model mismatch for " + serial)
            if (path / "state").read_text().strip() != "live":
                raise SetupError("Controller not live: " + serial)
            endpoint = (path / "device").resolve()
            bdf = endpoint.name
            namespaces = [p for p in Path("/sys/class/block").glob(path.name + "n*")
                          if re.fullmatch(r"nvme\d+n\d+", p.name)]
            if len(namespaces) != 1:
                raise SetupError("Expected one namespace for " + serial)
            namespace = namespaces[0]
            size = int((namespace / "size").read_text()) * 512
            if size < BLOCK_SIZE or size % 512:
                raise SetupError("Unexpected namespace geometry: " + serial)
            node = endpoint
            power = None
            owner = None
            while str(node).startswith("/sys/devices/"):
                for slot in Path("/sys/bus/pci/slots").glob("*"):
                    address = slot / "address"
                    if not address.is_file() or not (slot / "power").exists():
                        continue
                    addr = address.read_text().strip()
                    if node.name == addr or node.name.rsplit(".", 1)[0] == addr:
                        power, owner = slot / "power", node
                        break
                if power:
                    break
                node = node.parent
            if power is None:
                raise SetupError("Missing slot-power interface for " + serial)
            # Reject shared switch/root-port power domains, including NIC leaves.
            for device in Path("/sys/bus/pci/devices").glob("*"):
                actual = device.resolve()
                if actual == owner or actual == endpoint or owner not in actual.parents:
                    continue
                cls = (device / "class").read_text().strip()
                if not cls.startswith("0x0604"):
                    raise SetupError("Slot power also controls another device: " + str(device))
            if power.read_text().strip() != "1":
                raise SetupError("Slot is not powered on for " + serial)
            targets.append(Target(serial, "/dev/" + namespace.name, path.name,
                                  model, bdf, str(power), size,
                                  (endpoint / "current_link_speed").read_text().strip(),
                                  int((endpoint / "current_link_width").read_text())))
        serials = [target.serial for target in targets]
        if sorted(serials) != sorted(self.args.serials):
            raise SetupError("Requested serial set not found uniquely: " + repr(serials))
        return sorted(targets, key=lambda item: item.serial)

    def resolve(self, original):
        found = next(t for t in self.inventory() if t.serial == original.serial)
        if (found.bdf, found.power, found.size, found.model) != (
                original.bdf, original.power, original.size, original.model):
            raise TestError("Returning device identity/topology changed: " + original.serial)
        return dataclasses.replace(original, device=found.device,
                                   controller=found.controller)

    def occupancy(self, targets):
        blockers = []
        self.network_workloads = []
        _, processes, _ = self.command(["ps", "-eo", "pid=,comm="], "processes")
        for line in processes.splitlines():
            parts = line.split(None, 1)
            if len(parts) != 2 or int(parts[0]) == os.getpid():
                continue
            name = parts[1]
            if name.startswith("iperf"):
                self.network_workloads.append(line.strip())
                continue
            if re.search(r"^(fio|spdk|stress|memtester|ctyun|recordstore)", name):
                blockers.append("Active workload: " + line.strip())
        swaps = Path("/proc/swaps").read_text()
        for target in targets:
            _, text, _ = self.command(["lsblk", "-J", "-o", "NAME,TYPE,MOUNTPOINT",
                                       target.device], "mounts_" + target.serial)
            def walk(nodes):
                for node in nodes:
                    if node.get("mountpoint"):
                        blockers.append("Mounted target: " + json.dumps(node))
                    name = node["name"]
                    if "/dev/" + name in swaps:
                        blockers.append("Swap target: " + name)
                    if list((Path("/sys/class/block") / name / "holders").glob("*")):
                        blockers.append("Target has holders: " + name)
                    code, _, _ = self.command(["fuser", "/dev/" + name],
                                               "fuser_" + name, required=False)
                    if code == 0:
                        blockers.append("Open target device: /dev/" + name)
                    elif code != 1:
                        blockers.append("Unable to verify device occupancy: /dev/" + name)
                    walk(node.get("children", []))
            walk(json.loads(text)["blockdevices"])
        return blockers

    def check_link(self, target, directory):
        self.command(["lspci", "-s", target.bdf, "-vv"], "link_" + target.serial)
        endpoint = Path("/sys/bus/pci/devices") / target.bdf
        actual = (endpoint / "current_link_speed").read_text().strip()
        width = int((endpoint / "current_link_width").read_text())
        if actual != target.speed or width != target.width:
            raise TestError("Negotiated link changed for " + target.serial)
        # Establish the supported endpoint/upstream minimum before accepting it.
        parent = endpoint.resolve().parent
        cap_speed = (endpoint / "max_link_speed").read_text().strip()
        cap_width = int((endpoint / "max_link_width").read_text())
        if (parent / "max_link_speed").is_file():
            cap_speed = min([cap_speed, (parent / "max_link_speed").read_text().strip()],
                            key=lambda value: float(value.split()[0]))
            cap_width = min(cap_width, int((parent / "max_link_width").read_text()))
        if float(actual.split()[0]) != float(cap_speed.split()[0]) or width != cap_width:
            raise SetupError("Negotiated link is below supported maximum: " + target.serial)
        (directory / ("link_%05d.json" % self.command_number)).write_text(json.dumps({
            "serial": target.serial, "bdf": target.bdf,
            "speed": actual, "width": width}, indent=2), encoding="utf-8")

    def smart(self, target):
        _, text, _ = self.command(["nvme", "smart-log", target.device, "-o", "json"],
                                  "smart_" + target.serial)
        data = json.loads(text)
        fields = {key: int(data[key]) for key in
                  ("critical_warning", "media_errors", "num_err_log_entries")}
        if fields["critical_warning"]:
            raise TestError("SMART critical_warning is nonzero: " + target.serial)
        baseline = self.baseline_smart.get(target.serial)
        if baseline and fields["media_errors"] > baseline["media_errors"]:
            raise TestError("SMART media errors increased: " + target.serial)
        if baseline and fields["num_err_log_entries"] > baseline["num_err_log_entries"]:
            note = "NVMe error-log count increased: " + target.serial
            if note not in self.review_notes:
                self.review_notes.append(note)
        return fields

    def snapshot(self, label):
        for name, argv in [("dmesg", ["dmesg"]), ("sel", ["ipmitool", "sel", "elist"]),
                           ("nvme", ["nvme", "list", "-o", "json"])]:
            self.command(argv, label + "_" + name)
        if Path("/var/log/messages").is_file():
            self.command(["cat", "/var/log/messages"], label + "_messages", required=False)
        elif Path("/var/log/syslog").is_file():
            self.command(["cat", "/var/log/syslog"], label + "_messages", required=False)
        elif shutil.which("journalctl"):
            self.command(["journalctl", "-b", "--no-pager"], label + "_messages", required=False)

    def prepare(self):
        if os.name != "posix" or os.geteuid() != 0:
            raise SetupError("Run as root on the selected Linux host")
        _, host, _ = self.command(["dmidecode", "-s", "system-serial-number"], "host_serial")
        if host.strip() != self.args.expect_host_serial:
            raise SetupError("Host serial mismatch: " + host.strip())
        self.boot_id = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        source_hashes = {}
        for name in ("nvme_link_reset_test.py", "nvme_link_reset_test.sh", "slot_power_control.sh"):
            source = HERE / name
            source_hashes[name] = hashlib.sha256(source.read_bytes()).hexdigest()
            if name == "slot_power_control.sh":
                shutil.copyfile(source, self.attempt / name)
        (self.attempt / "executed_source_sha256.json").write_text(
            json.dumps(source_hashes, indent=2), encoding="utf-8")
        self.command(["bash", "-n", str(self.attempt / "slot_power_control.sh")],
                     "power_helper_syntax")
        self.command(["fio", "--version"], "fio_version")
        self.targets = self.inventory()
        (self.attempt / "targets.json").write_text(json.dumps(
            [dataclasses.asdict(t) for t in self.targets], indent=2), encoding="utf-8")
        blockers = self.occupancy(self.targets)
        poll = Path("/sys/module/pciehp/parameters/pciehp_poll_mode").read_text().strip()
        _, threads, _ = self.command(["ps", "-e", "-o", "comm="], "pciehp_threads")
        if poll in ("Y", "1") and "pciehp_poll" not in threads:
            blockers.append("pciehp polling selected without a polling worker")
        (self.attempt / "preflight.json").write_text(json.dumps({
            "blockers": blockers, "pciehp_poll_mode": poll,
            "boot_id": self.boot_id, "network_policy": "record_only",
            "network_workloads": self.network_workloads}, indent=2), encoding="utf-8")
        for target in self.targets:
            directory = self.attempt / target.serial
            directory.mkdir()
            self.check_link(target, directory)
            self.baseline_smart[target.serial] = self.smart(target)
            for phase in ("fill1", "fill1_tail", "fill2", "fill2_tail", "mixed",
                          "verify", "verify_tail", "write"):
                if phase.endswith("_tail") and (self.args.smoke or target.size % BLOCK_SIZE == 0):
                    continue
                seconds = self.args.verify_seconds if phase == "verify" else self.args.write_seconds
                argv = ["fio", *fio_options(target, phase, seconds, self.args.smoke)]
                self.command([*argv, "--parse-only"], "parse_" + phase + "_" + target.serial)
                (directory / (phase + "_argv.json")).write_text(json.dumps(argv, indent=2),
                                                                 encoding="utf-8")
        self.event("PREFLIGHT", targets=[dataclasses.asdict(t) for t in self.targets],
                   blockers=blockers, planned_rounds=self.args.rounds,
                   smoke=self.args.smoke, precondition_full_drive_passes=2,
                   network_workloads=self.network_workloads)
        if self.args.execute and blockers:
            raise SetupError("; ".join(blockers))
        return blockers

    def acquire_locks(self):
        import fcntl
        for path in (Path("/run/lock/ctc_nvme_linkreset.lock"), self.output / "run.lock"):
            handle = path.open("a")
            try:
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise SetupError("Another Link Reset runner owns " + str(path))
            self.locks.append(handle)

    def metadata(self):
        current = {"version": VERSION, "serials": sorted(self.args.serials),
                   "host_serial": self.args.expect_host_serial, "model": self.args.expect_model,
                   "rounds": self.args.rounds, "smoke": self.args.smoke,
                   "mixed_seconds": self.args.mixed_seconds, "off_seconds": self.args.off_seconds,
                   "write_seconds": self.args.write_seconds, "verify_seconds": self.args.verify_seconds,
                   "pattern": PATTERN, "recovery_timeout": self.args.recovery_timeout,
                   "network_policy": "record_only"}
        path = self.output / "run_metadata.json"
        if self.args.resume:
            if not path.is_file() or json.loads(path.read_text()) != current:
                raise SetupError("Resume configuration does not match the original run")
            for line in (self.output / "events.jsonl").read_text().splitlines():
                row = json.loads(line)
                if row["event"] == "ROUND_COMMITTED":
                    self.completed = max(self.completed, int(row["round"]))
        else:
            with path.open("x", encoding="utf-8") as handle:
                json.dump(current, handle, indent=2)

    def start_fio(self, target, phase, directory):
        target = self.resolve(target)
        folder = directory / target.serial
        folder.mkdir(parents=True, exist_ok=True)
        argv = ["fio", *fio_options(target, phase,
                 self.args.verify_seconds if phase == "verify" else self.args.write_seconds,
                 self.args.smoke), "--output-format=json", "--output=" + str(folder / (phase + ".json"))]
        (folder / (phase + "_command.json")).write_text(json.dumps({
            "argv": argv, "started": dt.datetime.now().astimezone().isoformat()}, indent=2),
            encoding="utf-8")
        out = (folder / (phase + ".stdout")).open("wb")
        err = (folder / (phase + ".stderr")).open("wb")
        process = subprocess.Popen(argv, stdout=out, stderr=err, cwd=folder,
                                   start_new_session=True)
        out.close()
        err.close()
        self.processes[target.serial] = (process, folder, phase, target)
        self.event("FIO_STARTED", serial=target.serial, phase=phase,
                   pid=process.pid, device=target.device)

    def progress(self, phase):
        disk_io = {}
        for serial, (_, _, _, target) in self.processes.items():
            try:
                disk_io[serial] = self.io_counts(target)
            except OSError:
                disk_io[serial] = None
        self.event("PROGRESS", phase=phase, completed_rounds=self.completed,
                   disk_read_write_ios=disk_io,
                   active={sn: {"pid": item[0].pid, "running": item[0].poll() is None}
                           for sn, item in self.processes.items()})
        if Path("/proc/sys/kernel/random/boot_id").read_text().strip() != self.boot_id:
            raise TestError("Host boot ID changed during Link Reset")

    def wait_jobs(self, cut_window=False):
        last = 0
        deadline = None
        phases = {item[2] for item in self.processes.values()}
        if cut_window:
            deadline = time.monotonic() + self.args.recovery_timeout
        elif phases == {"write"}:
            deadline = time.monotonic() + self.args.write_seconds + self.args.recovery_timeout
        elif phases in ({"verify"}, {"verify_tail"}):
            deadline = time.monotonic() + self.args.verify_seconds + self.args.recovery_timeout
        while any(item[0].poll() is None for item in self.processes.values()):
            if deadline is not None and time.monotonic() > deadline:
                raise TestError("Owned fio did not finish within its recovery allowance")
            if time.monotonic() - last >= 15:
                self.progress("waiting_fio")
                last = time.monotonic()
            time.sleep(1)
        for serial, (process, folder, phase, target) in list(self.processes.items()):
            rc = process.wait()
            (folder / (phase + "_exit.json")).write_text(json.dumps({
                "exit_code": rc, "finished": dt.datetime.now().astimezone().isoformat()}),
                encoding="utf-8")
            size = min(target.size, 64 * 1024 * 1024) if self.args.smoke else target.size
            expected = size % BLOCK_SIZE if phase.endswith("_tail") else size // BLOCK_SIZE * BLOCK_SIZE
            stats = validate_fio(read_json_output(folder / (phase + ".json")), phase,
                                 expected if phase.startswith(("fill1", "fill2")) else 0, cut_window)
            validate_fio_exit(rc, stats["error"], cut_window,
                              process.pid in self.interrupted_fio_pids)
            self.event("FIO_FINISHED", serial=serial, phase=phase, exit_code=rc, **stats)
            del self.processes[serial]

    def run_phase(self, phase, directory):
        for target in self.targets:
            if phase.endswith("_tail") and (self.args.smoke or target.size % BLOCK_SIZE == 0):
                continue
            self.start_fio(target, phase, directory)
        self.wait_jobs()

    @staticmethod
    def io_counts(target):
        values = (Path("/sys/class/block") / Path(target.device).name / "stat").read_text().split()
        return int(values[0]), int(values[4])

    def power(self, target, value, directory, label):
        helper = self.attempt / "slot_power_control.sh"
        def interrupt_after_ack():
            if target.serial not in self.processes:
                return
            process = self.processes[target.serial][0]
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGINT)
                    self.interrupted_fio_pids.add(process.pid)
                except ProcessLookupError:
                    pass
            self.event("MIXED_INTERRUPTED_AFTER_POWER_REQUEST", serial=target.serial,
                       pid=process.pid, acknowledgement_file=str(directory / ("power_write_" + label + ".result")))
        self.in_power = True
        try:
            code, _, _ = self.command(["bash", str(helper), str(value), target.power,
                                       str(directory), label], "power_" + label,
                                      timeout=60, required=False,
                                      ack_path=directory / ("power_write_" + label + ".result"),
                                      on_ack=interrupt_after_ack if value == 0 else None)
        finally:
            self.in_power = False
        if code == 124:
            self.power_timeouts.add(target.serial)
            raise SetupError("Slot-power operation timed out; no duplicate power request issued")
        if code:
            raise TestError("Slot-power operation failed for " + target.serial)
        if self.stop_requested:
            raise KeyboardInterrupt("Deferred signal after slot-power request completed")

    def test_round(self, number):
        directory = self.attempt / ("round_%04d" % number)
        directory.mkdir()
        self.event("ROUND_STARTED", round=number)
        before = {target.serial: self.io_counts(target) for target in self.targets}
        for target in self.targets:
            self.start_fio(target, "mixed", directory)
        deadline = time.monotonic() + self.args.mixed_seconds
        while time.monotonic() < deadline:
            if any(item[0].poll() is not None for item in self.processes.values()):
                raise TestError("Mixed fio exited before the slot-power window")
            time.sleep(0.5)
        for target in self.targets:
            reads, writes = self.io_counts(target)
            old_reads, old_writes = before[target.serial]
            if reads <= old_reads or writes <= old_writes:
                raise TestError("No measured mixed I/O before power-off: " + target.serial)
            self.resolve(target)
        # Reuse the original mixed-IO -> off -> on -> link/SMART -> write flow.
        for target in self.targets:
            folder = directory / target.serial
            if self.processes[target.serial][0].poll() is not None:
                raise TestError("Mixed fio exited before its own power-off request: " + target.serial)
            controller = Path("/sys/class/nvme") / target.controller
            if (controller / "serial").read_text().strip() != target.serial:
                raise TestError("Controller serial changed before power-off: " + target.serial)
            self.off_targets[target.serial] = target
            self.power(target, 0, folder, "off_" + target.serial)
            deadline = time.monotonic() + self.args.recovery_timeout
            while (Path("/sys/bus/pci/devices") / target.bdf).exists():
                if time.monotonic() > deadline:
                    raise TestError("Controller did not disappear: " + target.serial)
                time.sleep(0.25)
        time.sleep(self.args.off_seconds)
        for target in self.targets:
            if Path(target.power).read_text().strip() != "0":
                raise TestError("Slot powered on before dwell completed: " + target.serial)
        for process, _, _, _ in self.processes.values():
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGINT)
                    self.interrupted_fio_pids.add(process.pid)
                except ProcessLookupError:
                    pass
        for target in self.targets:
            self.power(target, 1, directory / target.serial, "on_" + target.serial)
            self.off_targets.pop(target.serial)
        deadline = time.monotonic() + self.args.recovery_timeout
        while True:
            try:
                returned = [self.resolve(target) for target in self.targets]
                break
            except (TestError, StopIteration, FileNotFoundError):
                if time.monotonic() > deadline:
                    raise TestError("Serials did not return within the recovery timeout")
                time.sleep(1)
        for target in returned:
            self.check_link(target, directory / target.serial)
            self.smart(target)
        self.wait_jobs(cut_window=True)
        self.run_phase("verify", directory)
        self.run_phase("verify_tail", directory)
        self.run_phase("write", directory)
        for target in self.targets:
            current = self.resolve(target)
            self.check_link(current, directory / target.serial)
            self.smart(current)
        self.completed = number
        self.event("ROUND_COMMITTED", round=number,
                   serials=[target.serial for target in self.targets])

    def cleanup(self):
        # Signal only process groups that this attempt created.
        for process, _, _, _ in self.processes.values():
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGINT)
                except ProcessLookupError:
                    pass
        self.stop_requested = False
        for target in list(self.off_targets.values()):
            if target.serial in self.power_timeouts:
                continue
            try:
                self.power(target, 1, self.attempt, "exit_restore_" + target.serial)
            except Exception as exc:
                self.event("RESTORE_ERROR", serial=target.serial, reason=str(exc))
        for process, _, _, _ in self.processes.values():
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                self.event("OWNED_FIO_STILL_RUNNING", pid=process.pid)

    def run(self):
        if self.args.execute:
            self.acquire_locks()
        blockers = self.prepare()
        if not self.args.execute:
            self.event("DRYRUN_COMPLETE", device_writes=0, power_writes=0, blockers=blockers,
                       network_workloads=self.network_workloads)
            return 0
        self.metadata()
        if self.completed >= self.args.rounds:
            raise SetupError("Requested rounds are already committed; no new run started")
        self.snapshot("baseline")
        self.event("PRECONDITION_STARTED", full_drive_passes=2,
                   resumed_from_round=self.completed, smoke=self.args.smoke)
        for phase in ("fill1", "fill2"):
            self.run_phase(phase, self.attempt / "precondition")
            self.run_phase(phase + "_tail", self.attempt / "precondition")
            self.event("FULL_DRIVE_FILL_COMMITTED", phase=phase,
                       bytes_per_serial={t.serial: min(t.size, 64 * 1024 * 1024)
                                         if self.args.smoke else t.size for t in self.targets})
        for number in range(self.completed + 1, self.args.rounds + 1):
            self.test_round(number)
        self.snapshot("final")
        self.event("COMPLETED", completed_rounds=self.completed,
                   serials=[target.serial for target in self.targets],
                   smoke=self.args.smoke, log_review_required=True,
                   review_notes=self.review_notes)
        return 0


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--execute", action="store_true")
    mode.add_argument("--dry-run", action="store_true", help="Default; read-only device checks")
    parser.add_argument("--serials", required=True, help="Explicit comma-separated NVMe serials")
    parser.add_argument("--expect-host-serial", required=True)
    parser.add_argument("--expect-model", required=True)
    parser.add_argument("--output", required=True, help="New result root, or original root with --resume")
    parser.add_argument("--rounds", type=int, default=500)
    parser.add_argument("--mixed-seconds", type=int, default=30)
    parser.add_argument("--off-seconds", type=int, default=5)
    parser.add_argument("--write-seconds", type=int, default=300)
    parser.add_argument("--verify-seconds", type=int, default=30)
    parser.add_argument("--recovery-timeout", type=int, default=90)
    parser.add_argument("--allow-concurrent-network", action="store_true",
                        help=argparse.SUPPRESS)  # Legacy no-op; network work is recorded by default.
    parser.add_argument("--resume", action="store_true", help="Continue after the last committed round")
    parser.add_argument("--smoke", action="store_true",
                        help="One 64-MiB cycle; separate evidence, never counted as formal coverage")
    args = parser.parse_args(argv)
    args.serials = args.serials.split(",")
    if len(set(args.serials)) != len(args.serials) or not all(
            re.fullmatch(r"[A-Za-z0-9_-]+", value) for value in args.serials):
        parser.error("Serials must be unique, non-empty hardware serial strings")
    for name in ("rounds", "mixed_seconds", "off_seconds", "write_seconds",
                 "verify_seconds", "recovery_timeout"):
        if getattr(args, name) <= 0:
            parser.error(name + " must be positive")
    if args.smoke:
        args.rounds, args.mixed_seconds, args.off_seconds = 1, 3, 3
        args.write_seconds, args.verify_seconds = 5, 5
    return args


def main(argv=None):
    runner = Runner(parse_args(argv))
    def interrupted(signum, frame):
        if runner.in_power:
            runner.stop_requested = True
            return
        raise KeyboardInterrupt("signal " + str(signum))
    signal.signal(signal.SIGINT, interrupted)
    signal.signal(signal.SIGTERM, interrupted)
    try:
        return runner.run()
    except KeyboardInterrupt as exc:
        runner.event("INTERRUPTED", completed_rounds=runner.completed, reason=str(exc))
        return 130
    except (TestError, OSError, ValueError, KeyError, StopIteration) as exc:
        runner.event("BLOCKED" if isinstance(exc, SetupError) else "FAILED",
                     completed_rounds=runner.completed, reason=str(exc))
        return 2 if isinstance(exc, SetupError) else 1
    finally:
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        runner.cleanup()


if __name__ == "__main__":
    sys.exit(main())
