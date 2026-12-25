#!/usr/bin/env python3
"""Linux-oriented offline unit tests, safe CLI smokes, and parser smokes.

Uses Python 3 standard library only, LF line endings, UTF-8 without BOM, and
zero dependency on `.git` metadata. Never auto-discovers tests under the repo
(specifically avoiding `memory-test-script/ecc/test_memscan.py`, which runs
live memory scanning routines).

CLI contract:
    python3 .github/scripts/ci_unit_and_cli.py --distro <debian|fedora> [--report-dir <dir>]
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import importlib.util
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from typing import Any, Callable, Dict, List, Optional, Sequence, Tuple

# Ensure in-process module imports (e.g. parser smoke helpers) never write
# `__pycache__` into the repository tree even when invoked without `-B`.
sys.dont_write_bytecode = True


REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
CLI_TIMEOUT_SECONDS = 15
UNIT_TIMEOUT_SECONDS = 60
PARSER_TIMEOUT_SECONDS = 30
IS_LINUX = sys.platform.startswith("linux")

# Part A: Explicitly whitelisted offline unittest directories ONLY.
# CRITICAL: NEVER auto-discover `memory-test-script/ecc/test_memscan.py`.
UNIT_TEST_SUITES: List[Dict[str, str]] = [
    {
        "name": "ctc_nvme_link_reset",
        "start_dir": "nvme-test-script/reliability/ctc_nvme_link_reset/tests",
        "cwd": "nvme-test-script/reliability/ctc_nvme_link_reset",
    },
    {
        "name": "cx6_resilient_stress_validation",
        "start_dir": "network-test-script/pressure/cx6_resilient_stress/validation",
        "cwd": "network-test-script/pressure/cx6_resilient_stress",
    },
    {
        "name": "nic_stress_suite_20261106",
        "start_dir": "telcom-qual-scipt/NIC/20261106_nic_stress_suite/tests",
        "cwd": "telcom-qual-scipt/NIC/20261106_nic_stress_suite",
    },
]

# Part B: Source-verified safe CLI invocations.
# Every entry below was inspected in source to confirm it exits before touching
# disks, network interfaces, BMC/IPMI endpoints, processes, kernel modules, or
# system files.
CLI_SMOKE_TARGETS: List[Dict[str, Any]] = [
    # --- nvme-test-script ---
    {
        "area": "nvme-test-script",
        "script": "nvme-test-script/reliability/ctc_nvme_link_reset/nvme_link_reset_test.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--serials",
        "verification": "argparse runs inside main() before Runner/device checks",
    },
    {
        "area": "nvme-test-script",
        "script": "nvme-test-script/reliability/ctc_nvme_link_reset/nvme_link_reset_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--serials",
        "verification": "wrapper executes python3 nvme_link_reset_test.py \"$@\"",
    },
    {
        "area": "nvme-test-script",
        "script": "nvme-test-script/performance/ctc_fio_scripts_v0.4/multi_disk_fio_scripts-V0.4/multi_disk_log_filter.sh",
        "runner": "bash",
        "args": ["-h"],
        "expected_rc": 1,
        "pattern": r"nvme_log_filter",
        "verification": "getopts -h calls usage() and exits 1 before disk/log functions",
    },
    {
        "area": "nvme-test-script",
        "script": "nvme-test-script/performance/ctc_fio_scripts_v0.4/single_disk_fio_scripts-V0.4/single_disk_traversal_log_filter.sh",
        "runner": "bash",
        "args": ["-h"],
        "expected_rc": 1,
        "pattern": r"ssd_log_filter",
        "verification": "getopts -h calls usage() and exits 1 before disk/log functions",
    },
    {
        "area": "nvme-test-script",
        "script": "nvme-test-script/spdk/spdk_perf_multi.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--devices",
        "verification": "CRLF fixed; --help exits 0 in main() before preflight; EXIT trap runs empty-state no-ops only",
    },
    # --- storage-test-script ---
    {
        "area": "storage-test-script",
        "script": "storage-test-script/performance/ezFIO-MOD/ezfio.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--drive",
        "linux_only": True,
        "verification": "imports pwd at top level; ParseArgs() executes before CheckAdmin()/FindFIO()",
    },
    {
        "area": "storage-test-script",
        "script": "storage-test-script/performance/ezFIO-MOD/combine.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--source",
        "linux_only": True,
        "verification": "imports pwd at top level; ParseArgs() exits 0 cleanly (ODS merge covered in Part C)",
    },
    {
        "area": "storage-test-script",
        "script": "storage-test-script/pressure/fio_stress_48h.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"Usage:",
        "verification": "usage() exits 0 before root/tool checks and mkdir",
    },
    {
        "area": "storage-test-script",
        "script": "storage-test-script/pressure/fio_stress_48h.sh",
        "runner": "bash",
        "args": ["--dryrun"],
        "expected_rc": 0,
        "pattern": r"DRYRUN MODE",
        "verification": "DRYRUN block prints plan and exits 0 before root/tool checks and mkdir",
    },
    {
        "area": "storage-test-script",
        "script": "storage-test-script/hotplug/sata_sas_hotplug/sata_sas_hotplug_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--case",
        "verification": "usage() exits 0 before parameter validation or disk access",
    },
    # --- memory-test-script ---
    {
        "area": "memory-test-script",
        "script": "memory-test-script/pressure/memory_pressure_linux/launch.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 2,
        "pattern": r"Usage:",
        "verification": "$# -lt 2 exits 2 with usage before tmux/sha256sum/mkdir checks",
    },
    {
        "area": "memory-test-script",
        "script": "memory-test-script/pressure/memory_pressure_linux/memory_suite.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"preflight",
        "verification": "argparse runs before Linux/root/fcntl checks",
    },
    {
        "area": "memory-test-script",
        "script": "memory-test-script/performance/perf_intel_mlc/run_lat_mlc_tests.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"(?i)usage",
        "verification": "resolve_requested_runtime_options handles --help and exits 0 before require_command",
    },
    {
        "area": "memory-test-script",
        "script": "memory-test-script/qualification/ctyun_ddr5_mem_suite/memory_perf_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"Usage:",
        "verification": "case --help calls usage() without calling init_result_dir",
    },
    {
        "area": "memory-test-script",
        "script": "memory-test-script/qualification/hygon_avl_memory/avl-environment/run-avl-pressure.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"expected_serial",
        "linux_only": True,
        "verification": "imports fcntl at top level; argparse runs before mkdir/DMI/dmidecode",
    },
    # --- network-test-script ---
    {
        "area": "network-test-script",
        "script": "network-test-script/pressure/cx6_resilient_stress/controller.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"plan",
        "linux_only": True,
        "verification": "imports fcntl at top level; argparse runs before lock/profile/network",
    },
    {
        "area": "network-test-script",
        "script": "network-test-script/pressure/cx6_resilient_stress/nic_stress.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"plan",
        "linux_only": True,
        "verification": "wrapper executes python3 -u controller.py \"$@\"",
    },
    {
        "area": "network-test-script",
        "script": "network-test-script/performance/cx6_25g_ethernet_perf/cx6_stream_worker.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"qdisc",
        "verification": "pure stdlib argparse; no top-level side effects",
    },
    {
        "area": "network-test-script",
        "script": "network-test-script/performance/cx6_rdma_perf/rdma_perf_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"selftest",
        "linux_only": True,
        "verification": "embedded python3 imports fcntl, runs pure in-memory validate_config(), then argparse",
    },
    {
        "area": "network-test-script",
        "script": "network-test-script/qualification/netswift_rp1000_4p/stress/bin/multi_ip_iperf2.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--iperf-bin",
        "verification": "pure stdlib argparse; exits before spawning iperf",
    },
    # --- ali-qual-script ---
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/mixed_pressure_7x24/mixed_pressure_7x24.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 1,
        "pattern": r"start\|stop\|status",
        "verification": "CRLF fixed; case wildcard calls usage() and exits 1 before any action",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/kdump_auto_test/kdump_auto_test.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--crash-method",
        "assert_empty_cwd": True,
        "verification": "configure_logging() deferred until after parse_args(); verified zero files created in cwd",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/nvme_storage_perf/perf_report.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"parse",
        "verification": "pure stdlib argparse in main()",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/run_tests.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--list",
        "verification": "option loop exits 0 before device checks or writes",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/run_tests.sh",
        "runner": "bash",
        "args": ["--list"],
        "expected_rc": 0,
        "pattern": r"01_seq_read",
        "verification": "prints CASE_REGISTRY baseline entries and exits 0",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/run_tests.sh",
        "runner": "bash",
        "args": ["--list-parallel"],
        "expected_rc": 0,
        "pattern": r"14_gc_rand_read_qos",
        "verification": "prints CASE_REGISTRY parallel entries and exits 0",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/run_orchestrate.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"dry-run",
        "verification": "option loop exits 0 before acquire_orchestrate_lock",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/clean_results.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--dry-run",
        "verification": "option loop exits 0 before inspecting or removing RESULTS_ROOT",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/pack_results.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--dry-run",
        "verification": "option loop exits 0 before checking RESULTS_ROOT or creating archive",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/disk_switch.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"to-kernel",
        "verification": "option loop exits 0 before sysfs checks or binding",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/env_check.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"env_check",
        "verification": "option loop exits 0 before hardware/tool inspection",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/numa/numa_check.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--cores-per-disk",
        "verification": "early case block prints header and exits 0 before reading /sys",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/tools/numa_topo.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--cores-per-disk",
        "verification": "early case block prints header and exits 0 before reading /sys",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/tools/case22_data_retention.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--day0",
        "verification": "option loop calls usage() and exits 0 immediately",
    },
    {
        "area": "ali-qual-script",
        "script": "ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/recordstoreperf_tools/tools/pin_hot_threads.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--disk-conf",
        "verification": "option loop calls usage 0 before /proc or taskset checks",
    },
    # --- telcom-qual-scipt ---
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/NVMESSD/03_热插拔/nvme_hotplug_unified_v2.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--mode",
        "verification": "usage() exits 0 before validation or disk/PCIe access",
    },
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/cx6_stream_worker.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"qdisc",
        "verification": "pure stdlib argparse; no top-level side effects",
    },
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/RAID-HDD/01_Performance/HDD/hdd_fio_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 1,
        "pattern": r"--report-only",
        "verification": "usage() exits 1 before reading conf or touching devices",
    },
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/RAID-HDD/01_Performance/SSD/hdd_fio_test.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 1,
        "pattern": r"--report-only",
        "verification": "usage() exits 1 before reading conf or touching devices",
    },
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/NIC/20261106_nic_stress_suite/controller.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"restore",
        "linux_only": True,
        "verification": "imports fcntl at top level; argparse runs before lock/network (file has CRLF)",
    },
    {
        "area": "telcom-qual-scipt",
        "script": "telcom-qual-scipt/NIC/20261106_nic_stress_suite/nic_stress.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"restore",
        "linux_only": True,
        "verification": "wrapper executes python3 -u controller.py \"$@\"",
    },
    # --- universal-script ---
    {
        "area": "universal-script",
        "script": "universal-script/bmc/ipmi_ac_guardian.py",
        "runner": "python",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--check-only",
        "verification": "fcntl import guarded by try/except; argparse runs before IPMI calls",
    },
    {
        "area": "universal-script",
        "script": "universal-script/bmc/ipmi_periodic_poweron.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 1,
        "pattern": r"ipmi_periodic_poweron",
        "verification": "usage() prints header and exits 1 before require_ipmitool/prompt_password",
    },
    {
        "area": "universal-script",
        "script": "universal-script/diagnostics/collect_kernel_headers_minimal.sh",
        "runner": "bash",
        "args": ["--help"],
        "expected_rc": 0,
        "pattern": r"--input-dir",
        "verification": "parse_args handles -h|--help and exits 0 before validate_args/copy",
    },
]

# Documented exclusions discovered during source audit.
EXCLUDED_CLI_CANDIDATES: List[Dict[str, str]] = [
    {
        "script": "memory-test-script/ecc/test_memscan.py",
        "reason": "Executes live mem_region.get_memory_region() and access_memory.mem_scan()",
    },
    {
        "script": "storage-test-script/performance/disk_latency_sweep.sh",
        "reason": "Ignores --help and proceeds to fio/lsblk/mkdir ./fio_results",
    },
    {
        "script": "telcom-qual-scipt/NVMESSD/05_NVMe功能测试/03_日志与SMART/nvme_get_log_test.sh",
        "reason": "Ignores --help, creates log dir, and calls nvme",
    },
    {
        "script": "nvme-test-script/functional test script/nvme_log_query_test.sh",
        "reason": "Ignores --help, creates log dir, and calls nvme",
    },
    {
        "script": "nvme-test-script/diagnostics/stall_collect_20261014.sh",
        "reason": "No --help handler; writes /tmp archive and reads journalctl/dmesg/lspci",
    },
    {
        "script": "universal-script/stability/ctyun_reboot_cycle/*/ctyun_cycle_launch.sh",
        "reason": "Executes dmidecode at top level before argument parsing",
    },
    {
        "script": "network-test-script/qualification/nic_qual_scripts/fw_upgrade_control/fw_test_control.sh",
        "reason": "Requires credential env vars and invokes SSH commands",
    },
]

EXCLUDED_PARSER_CANDIDATES: List[Dict[str, str]] = [
    {
        "script": "telcom-qual-scipt/RAID-HDD/02_Stress48h/analyze_stress.py",
        "reason": "Hardcoded local Windows path executed at module top level",
    },
    {
        "script": "telcom-qual-scipt/RAID-HDD/02_Stress48h/check_stress_evidence.py",
        "reason": "Hardcoded local Windows path executed at module top level",
    },
    {
        "script": "ali-qual-script/power_measurement/specpower_sampling/controller/fill_template.py",
        "reason": "Requires third-party openpyxl",
    },
    {
        "script": "nvme-test-script/qualification/ctc_nvme_cloud_qual_suite/nvme_fio_engine.py",
        "reason": "Requires third-party pandas",
    },
    {
        "script": "telcom-qual-scipt/NVMESSD/09_7.68T结果整理辅助/*.mjs",
        "reason": "Requires @oai/artifact-tool and hardcoded local xlsx paths",
    },
]


def clean_env() -> Dict[str, str]:
    env = os.environ.copy()
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["PYTHONUTF8"] = "1"
    env["LC_ALL"] = "C.UTF-8" if IS_LINUX else env.get("LC_ALL", "")
    return env


def has_crlf(path: pathlib.Path) -> bool:
    try:
        return b"\r\n" in path.read_bytes()
    except OSError:
        return False


def clip(text: str, limit: int = 800) -> str:
    text = text.strip()
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated {len(text) - limit} chars]"


def parse_unittest_summary(output: str) -> Dict[str, int]:
    ran = 0
    failures = 0
    errors = 0
    skipped = 0
    m_ran = re.search(r"Ran\s+(\d+)\s+tests?\s+in\s+", output)
    if m_ran:
        ran = int(m_ran.group(1))
    m_status = re.search(r"^(?:OK|FAILED)\s*\(([^)]+)\)", output, re.MULTILINE)
    if m_status:
        details = m_status.group(1)
        for key in ("failures", "errors", "skipped"):
            m_k = re.search(rf"{key}=(\d+)", details)
            if m_k:
                if key == "failures":
                    failures = int(m_k.group(1))
                elif key == "errors":
                    errors = int(m_k.group(1))
                else:
                    skipped = int(m_k.group(1))
    return {"ran": ran, "failures": failures, "errors": errors, "skipped": skipped}


def run_part_a_unit_tests() -> List[Dict[str, Any]]:
    results: List[Dict[str, Any]] = []
    env = clean_env()
    for suite in UNIT_TEST_SUITES:
        name = suite["name"]
        start_dir = REPO_ROOT / suite["start_dir"]
        cwd = REPO_ROOT / suite["cwd"]
        record: Dict[str, Any] = {
            "name": name,
            "start_dir": suite["start_dir"],
            "cwd": suite["cwd"],
            "status": "fail",
            "returncode": None,
            "ran": 0,
            "failures": 0,
            "errors": 0,
            "skipped": 0,
            "duration_s": 0.0,
            "detail": "",
        }
        if not start_dir.is_dir():
            record["detail"] = f"missing test directory: {start_dir}"
            results.append(record)
            continue
        cmd = [
            sys.executable,
            "-B",
            "-m",
            "unittest",
            "discover",
            "-s",
            str(start_dir),
            "-v",
        ]
        t0 = time.monotonic()
        try:
            proc = subprocess.run(
                cmd,
                cwd=str(cwd),
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=UNIT_TIMEOUT_SECONDS,
            )
            record["duration_s"] = round(time.monotonic() - t0, 3)
            record["returncode"] = proc.returncode
            counts = parse_unittest_summary(proc.stdout)
            record.update(counts)
            if proc.returncode == 0 and counts["ran"] > 0 and counts["failures"] == 0 and counts["errors"] == 0:
                record["status"] = "pass"
                record["detail"] = f"ran={counts['ran']} skipped={counts['skipped']}"
            else:
                record["status"] = "fail"
                record["detail"] = clip(proc.stdout[-1200:] if len(proc.stdout) > 1200 else proc.stdout, 1200)
        except subprocess.TimeoutExpired:
            record["duration_s"] = round(time.monotonic() - t0, 3)
            record["detail"] = f"timed out after {UNIT_TIMEOUT_SECONDS}s"
        except Exception as exc:
            record["duration_s"] = round(time.monotonic() - t0, 3)
            record["detail"] = f"exception: {exc}"
        results.append(record)
    return results


def resolve_bash() -> Optional[str]:
    found = shutil.which("bash")
    if not found:
        return None
    if not IS_LINUX and sys.platform == "win32":
        # Ignore the Windows System32 WSL launcher stub when running natively on Windows.
        norm = found.replace("/", "\\").lower()
        if norm.endswith("\\system32\\bash.exe") or norm.endswith("\\sysnative\\bash.exe"):
            return None
    return found


def run_part_b_cli_smoke(bash_path: Optional[str]) -> List[Dict[str, Any]]:
    results: List[Dict[str, Any]] = []
    env = clean_env()
    with tempfile.TemporaryDirectory(prefix="sit_ci_cli_") as tmpdir:
        for idx, target in enumerate(CLI_SMOKE_TARGETS):
            rel_script = target["script"]
            script_path = REPO_ROOT / rel_script
            runner = target["runner"]
            args = list(target["args"])
            expected_rc = int(target["expected_rc"])
            pattern = target["pattern"]
            linux_only = bool(target.get("linux_only", False))
            assert_empty_cwd = bool(target.get("assert_empty_cwd", False))
            run_cwd = pathlib.Path(tmpdir) / f"case_{idx}" if assert_empty_cwd else pathlib.Path(tmpdir)
            if assert_empty_cwd:
                run_cwd.mkdir(parents=True, exist_ok=True)
            record: Dict[str, Any] = {
                "area": target["area"],
                "script": rel_script,
                "runner": runner,
                "args": args,
                "expected_rc": expected_rc,
                "pattern": pattern,
                "crlf": False,
                "status": "fail",
                "returncode": None,
                "duration_s": 0.0,
                "detail": "",
            }
            if not script_path.is_file():
                record["detail"] = f"missing script: {rel_script}"
                results.append(record)
                continue
            record["crlf"] = has_crlf(script_path)
            if runner == "bash" and record["crlf"]:
                record["detail"] = "refused to execute CRLF .sh script in smoke whitelist"
                results.append(record)
                continue
            if linux_only and not IS_LINUX:
                record["status"] = "skipped"
                record["detail"] = "linux_only (requires POSIX fcntl/env)"
                results.append(record)
                continue
            if runner == "bash":
                if not bash_path:
                    if IS_LINUX:
                        record["status"] = "fail"
                        record["detail"] = "bash not found on Linux CI"
                    else:
                        record["status"] = "skipped"
                        record["detail"] = "bash not available on non-Linux host"
                    results.append(record)
                    continue
                cmd = [bash_path, str(script_path), *args]
            else:
                cmd = [sys.executable, "-B", str(script_path), *args]
            t0 = time.monotonic()
            try:
                proc = subprocess.run(
                    cmd,
                    cwd=str(run_cwd),
                    env=env,
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=CLI_TIMEOUT_SECONDS,
                )
                record["duration_s"] = round(time.monotonic() - t0, 3)
                record["returncode"] = proc.returncode
                out = proc.stdout or ""
                leftover = sorted(p.name for p in run_cwd.iterdir()) if assert_empty_cwd else []
                if proc.returncode != expected_rc:
                    record["detail"] = f"rc={proc.returncode}, expected {expected_rc}; output={clip(out, 400)}"
                elif not out.strip():
                    record["detail"] = "empty output"
                elif not re.search(pattern, out):
                    record["detail"] = f"pattern {pattern!r} not found in output={clip(out, 400)}"
                elif leftover:
                    record["detail"] = f"unexpected files written in cwd: {leftover}"
                else:
                    record["status"] = "pass"
                    if record["crlf"]:
                        record["detail"] = "matched (note: source file has CRLF)"
                    else:
                        record["detail"] = "matched"
            except subprocess.TimeoutExpired:
                record["duration_s"] = round(time.monotonic() - t0, 3)
                record["detail"] = f"timed out after {CLI_TIMEOUT_SECONDS}s"
            except Exception as exc:
                record["duration_s"] = round(time.monotonic() - t0, 3)
                record["detail"] = f"exception: {exc}"
            results.append(record)
    return results


def _parser_perf_report(tmpdir: pathlib.Path, env: Dict[str, str], _bash: Optional[str]) -> Tuple[str, str]:
    script = REPO_ROOT / "ali-qual-script/nvme_storage_perf/perf_report.py"
    base = tmpdir / "perf_base"
    perf_dir = base / "perf_data"
    mon_dir = base / "monitor"
    temp_dir = base / "temp"
    inv_dir = base / "inventory"
    for d in (perf_dir, mon_dir, temp_dir, inv_dir):
        d.mkdir(parents=True, exist_ok=True)

    def fio_payload(name: str, side: str, iops: float, bw_bytes: int, lat_ns_mean: float) -> Dict[str, Any]:
        zero = {"iops": 0.0, "bw_bytes": 0, "lat_ns": {"mean": 0.0}}
        active = {"iops": iops, "bw_bytes": bw_bytes, "lat_ns": {"mean": lat_ns_mean}}
        return {
            "jobs": [
                {
                    "jobname": name,
                    "read": active if side == "read" else zero,
                    "write": active if side == "write" else zero,
                }
            ]
        }

    (perf_dir / "formal_multi_SR_jobs1.json").write_text(
        json.dumps(fio_payload("nvme0n1", "read", 10000.0, 12_000_000_000, 100_000.0)),
        encoding="utf-8",
    )
    (perf_dir / "formal_multi_RR_jobs4.json").write_text(
        json.dumps(fio_payload("nvme0n1", "read", 1_000_000.0, 4_096_000_000, 80_000.0)),
        encoding="utf-8",
    )
    (perf_dir / "spec_single_SR.json").write_text(
        json.dumps(fio_payload("nvme0n1", "read", 100_000.0, 13_500_000_000, 9_000.0)),
        encoding="utf-8",
    )
    (perf_dir / "lat_single_RR.json").write_text(
        json.dumps(fio_payload("nvme0n1", "read", 20_000.0, 81_920_000, 50_000.0)),
        encoding="utf-8",
    )

    iostat_sr = (
        "Device r/s w/s rmB/s wmB/s\n"
        "nvme0n1 9000.0 0.0 11800.0 0.0\n\n"
        "Device r/s w/s rmB/s wmB/s\n"
        "nvme0n1 10000.0 0.0 12000.0 0.0\n"
    )
    iostat_rr = (
        "Device r/s w/s rmB/s wmB/s\n"
        "nvme0n1 900000.0 0.0 3600.0 0.0\n\n"
        "Device r/s w/s rmB/s wmB/s\n"
        "nvme0n1 1000000.0 0.0 4096.0 0.0\n\n"
        "Device r/s w/s rmB/s wmB/s\n"
        "nvme0n1 1000000.0 0.0 4096.0 0.0\n"
    )
    (mon_dir / "multi_SR_jobs1_iostat.log").write_text(iostat_sr, encoding="utf-8")
    (mon_dir / "multi_RR_jobs4_iostat.log").write_text(iostat_rr, encoding="utf-8")
    (temp_dir / "sample_elist.log").write_text(
        "##### 2026-01-01 00:00:00 #####\n"
        "Inlet_Temp | 01h | ok | 7.1 | 24 degrees C\n",
        encoding="utf-8",
    )
    (temp_dir / "sample_nvme_temp.log").write_text(
        "2026-01-01 00:00:00 nvme0n1 37\n",
        encoding="utf-8",
    )
    (inv_dir / "spec_values.txt").write_text("SR_MBPS=14200\n", encoding="utf-8")

    proc = subprocess.run(
        [sys.executable, "-B", str(script), "parse", "-b", str(base)],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} output={clip(proc.stdout, 400)}"

    csv_dir = base / "csv"
    expected_files = [
        "formal_results.csv",
        "spec_results.csv",
        "lat_results.csv",
        "consistency_RR.csv",
        "consistency_meta.json",
        "crosscheck.csv",
        "uniformity.csv",
        "spec_check.csv",
        "temp_elist.csv",
        "temp_nvme.csv",
        "temp_summary.csv",
    ]
    missing = [name for name in expected_files if not (csv_dir / name).is_file()]
    if missing:
        return "fail", f"missing outputs: {missing}"

    with (csv_dir / "spec_check.csv").open(encoding="utf-8", newline="") as fh:
        rows = list(csv.DictReader(fh))
    if len(rows) != 1 or rows[0]["verdict"] != "PASS" or float(rows[0]["measured"]) != 13500.0:
        return "fail", f"unexpected spec_check.csv rows: {rows}"

    meta = json.loads((csv_dir / "consistency_meta.json").read_text(encoding="utf-8"))
    if meta.get("RR", {}).get("n_kept") != 2:
        return "fail", f"unexpected consistency_meta.json: {meta}"

    return "pass", f"generated {len(expected_files)} artifacts; spec_check=PASS"


def _parser_summarize_latency(tmpdir: pathlib.Path, env: Dict[str, str], _bash: Optional[str]) -> Tuple[str, str]:
    script = REPO_ROOT / "telcom-qual-scipt/NVMESSD/08_NVMe长时间压力/summarize_latency.py"
    in_json = tmpdir / "fio_synthetic.json"
    out_csv = tmpdir / "latency_summary.csv"
    payload = {
        "jobs": [
            {
                "jobname": "randread_4k",
                "error": 0,
                "read": {
                    "total_ios": 1000,
                    "io_bytes": 4096000,
                    "lat_ns": {"min": 10000, "mean": 150000, "max": 900000},
                },
                "write": {
                    "total_ios": 500,
                    "io_bytes": 2048000,
                    "lat_us": {"min": 20.0, "mean": 45.5, "max": 120.0},
                },
                "trim": {"total_ios": 0, "io_bytes": 0},
            }
        ]
    }
    in_json.write_text(json.dumps(payload), encoding="utf-8")

    proc = subprocess.run(
        [sys.executable, "-B", str(script), str(in_json), str(out_csv)],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} output={clip(proc.stdout, 400)}"
    with out_csv.open(encoding="utf-8", newline="") as fh:
        rows = list(csv.DictReader(fh))
    if len(rows) != 2:
        return "fail", f"expected 2 rows, got {len(rows)}: {rows}"
    if float(rows[0]["mean_us"]) != 150.0 or float(rows[1]["mean_us"]) != 45.5:
        return "fail", f"unexpected latency conversion: {rows}"
    if rows[0]["fio_error"] != "0" or rows[1]["fio_error"] != "0":
        return "fail", f"unexpected fio_error field: {rows}"
    return "pass", "converted lat_ns and lat_us rows cleanly"


def _parser_rdma_selftest(tmpdir: pathlib.Path, env: Dict[str, str], bash_path: Optional[str]) -> Tuple[str, str]:
    if not IS_LINUX:
        return "skipped", "linux_only (embedded script imports fcntl)"
    if not bash_path:
        return "fail", "bash not found on Linux CI"
    script = REPO_ROOT / "network-test-script/performance/cx6_rdma_perf/rdma_perf_test.sh"
    proc = subprocess.run(
        [bash_path, str(script), "selftest"],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} output={clip(proc.stdout, 600)}"
    counts = parse_unittest_summary(proc.stdout)
    if counts["ran"] == 0 or counts["failures"] or counts["errors"]:
        return "fail", f"unexpected unittest result: {counts} output={clip(proc.stdout, 400)}"
    return "pass", f"embedded unittest ran={counts['ran']} skipped={counts['skipped']}"


def _parser_rdma_plan(tmpdir: pathlib.Path, env: Dict[str, str], bash_path: Optional[str]) -> Tuple[str, str]:
    if not IS_LINUX:
        return "skipped", "linux_only (embedded script imports fcntl)"
    if not bash_path:
        return "fail", "bash not found on Linux CI"
    script = REPO_ROOT / "network-test-script/performance/cx6_rdma_perf/rdma_perf_test.sh"
    proc = subprocess.run(
        [bash_path, str(script), "plan"],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} stderr={clip(proc.stderr, 400)}"
    data = json.loads(proc.stdout)
    if data.get("point_count") != 952 or len(data.get("case_names", {})) != 8:
        return "fail", f"unexpected plan metadata: point_count={data.get('point_count')} cases={len(data.get('case_names', {}))}"
    return "pass", "point_count=952 cases=8"


def _parser_controller_plan(rel_script: str, require_ipv6_capable: bool) -> Callable[[pathlib.Path, Dict[str, str], Optional[str]], Tuple[str, str]]:
    def _run(tmpdir: pathlib.Path, env: Dict[str, str], _bash: Optional[str]) -> Tuple[str, str]:
        if not IS_LINUX:
            return "skipped", "linux_only (controller imports fcntl)"
        script = REPO_ROOT / rel_script
        proc = subprocess.run(
            [sys.executable, "-B", str(script), "plan", "--mode", "smoke"],
            cwd=str(tmpdir),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=PARSER_TIMEOUT_SECONDS,
        )
        if proc.returncode != 0:
            return "fail", f"rc={proc.returncode} stderr={clip(proc.stderr, 400)}"
        items = json.loads(proc.stdout)
        if not isinstance(items, list) or not items:
            return "fail", f"expected non-empty plan list, got {type(items).__name__}"
        if not all("case" in it and "duration_seconds" in it for it in items):
            return "fail", f"plan entries missing expected keys: {items[:2]}"
        cases = [it["case"] for it in items]
        if require_ipv6_capable and "physical" not in cases:
            return "fail", f"expected physical case in plan, got {cases}"
        return "pass", f"smoke plan cases={len(items)} ({','.join(cases)})"
    return _run


def _parser_cx6_stream_worker(tmpdir: pathlib.Path, _env: Dict[str, str], _bash: Optional[str]) -> Tuple[str, str]:
    script = REPO_ROOT / "network-test-script/performance/cx6_25g_ethernet_perf/cx6_stream_worker.py"
    spec = importlib.util.spec_from_file_location("cx6_stream_worker_ci", script)
    if spec is None or spec.loader is None:
        return "fail", "could not load module spec"
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)

    cpus = mod.cpu_list("0-2,5")
    if cpus != [0, 1, 2, 5]:
        return "fail", f"cpu_list mismatch: {cpus}"

    tcp_sample = (
        "MIGRATED TCP STREAM TEST\n"
        "Recv   Send    Send\n"
        "Socket Socket  Message  Elapsed\n"
        "Size   Size    Size     Time     Throughput\n"
        "bytes  bytes   bytes    secs.    10^6bits/sec\n\n"
        "131072 16384 16384 10.00 23456.78\n"
    )
    tcp = mod.parse_netperf(tcp_sample, "TCP_STREAM")
    if tcp["mbps"] != 23456.78 or tcp["lost"] != 0:
        return "fail", f"unexpected TCP parse: {tcp}"

    udp_sample = (
        "MIGRATED UDP STREAM TEST\n"
        "131072 2048 10.00 1000 0 1638.40\n"
        "131072 10.00 980 1605.63\n"
    )
    udp = mod.parse_netperf(udp_sample, "UDP_STREAM")
    if udp["mbps"] != 1605.63 or udp["lost"] != 20 or udp["errors"] != 0:
        return "fail", f"unexpected UDP parse: {udp}"

    return "pass", "cpu_list, TCP_STREAM, and UDP_STREAM parsed accurately"


def _parser_temp_format(tmpdir: pathlib.Path, env: Dict[str, str], bash_path: Optional[str]) -> Tuple[str, str]:
    if not bash_path:
        if IS_LINUX:
            return "fail", "bash not found on Linux CI"
        return "skipped", "bash not available on non-Linux host"
    script = REPO_ROOT / "nvme-test-script/performance/ctc_fio_scripts_v0.4/single_nvme_stress/temp_format.sh"
    if has_crlf(script):
        return "fail", "temp_format.sh has CRLF line endings"
    (tmpdir / "nvme0n1_temp.log").write_text("42\n43\n45\n", encoding="utf-8")
    proc = subprocess.run(
        [bash_path, str(script)],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} output={clip(proc.stdout, 400)}"
    out_file = tmpdir / "nvme0n1_temperature.log"
    if not out_file.is_file():
        return "fail", "nvme0n1_temperature.log not produced"
    lines = [line.strip() for line in out_file.read_text(encoding="utf-8").splitlines() if line.strip()]
    expected = ["1, 42", "2, 43", "3, 45"]
    if lines != expected:
        return "fail", f"expected {expected}, got {lines}"
    return "pass", "formatted 3 synthetic temperature samples"


def _parser_ezfio_combine_ods(tmpdir: pathlib.Path, env: Dict[str, str], _bash: Optional[str]) -> Tuple[str, str]:
    if not IS_LINUX:
        return "skipped", "linux_only (script imports pwd)"
    script = REPO_ROOT / "storage-test-script/performance/ezFIO-MOD/combine.py"
    source_ods = tmpdir / "source.ods"
    append_ods = tmpdir / "append.ods"
    combined_ods = tmpdir / "combined.ods"

    mimetype = "application/vnd.oasis.opendocument.spreadsheet"
    src_content = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<office:document-content><office:body><office:spreadsheet>'
        '<table:table table:name="Tests"><table:table-row><table:table-cell><text:p>src</text:p></table:table-cell></table:table-row></table:table>'
        '<table:named-expressions/>'
        '</office:spreadsheet></office:body></office:document-content>'
    )
    app_content = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<office:document-content><office:body><office:spreadsheet>'
        '<table:table table:name="Tests"><table:table-row><table:table-cell><text:p>app1</text:p></table:table-cell></table:table-row></table:table>'
        '<table:table table:name="Timeseries"><table:table-row><table:table-cell><text:p>ts1</text:p></table:table-cell></table:table-row></table:table>'
        '<table:named-expressions/>'
        '</office:spreadsheet></office:body></office:document-content>'
    )
    obj_content = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<office:document-content>'
        '<style:style style:name="ch1"><style:graphic-properties svg:stroke-color="#112233"/></style:style>'
        '<chart:chart><chart:title/><chart:plot-area>'
        '<chart:series chart:style-name="ch1" loext:label-string="base" chart:values-cell-range-address="Tests.A1:A1"></chart:series>'
        '</chart:plot-area></chart:chart>'
        '<table:table table:name="local-table"><table:table-row/></table:table>'
        '</office:document-content>'
    )
    manifest_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<manifest:manifest>\n'
        ' <manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.spreadsheet"/>\n'
        ' <manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>\n'
        ' <manifest:file-entry manifest:full-path="ObjectReplacements/Object 1" manifest:media-type="application/x-openoffice-gdimetafile"/>\n'
        ' <manifest:file-entry manifest:full-path="Thumbnails/thumbnail.png" manifest:media-type="image/png"/>\n'
        '</manifest:manifest>\n'
    )

    with zipfile.ZipFile(source_ods, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("mimetype", mimetype, compress_type=zipfile.ZIP_STORED)
        zf.writestr("content.xml", src_content.encode("utf-8"))
        zf.writestr("Object 1/content.xml", obj_content.encode("utf-8"))
        zf.writestr("META-INF/manifest.xml", manifest_xml.encode("utf-8"))
        zf.writestr("ObjectReplacements/Object 1", b"dummy-binary-replacement")
        zf.writestr("Thumbnails/thumbnail.png", b"dummy-png")

    with zipfile.ZipFile(append_ods, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("mimetype", mimetype, compress_type=zipfile.ZIP_STORED)
        zf.writestr("content.xml", app_content.encode("utf-8"))

    proc = subprocess.run(
        [
            sys.executable,
            "-B",
            str(script),
            "--source",
            str(source_ods),
            "--append",
            str(append_ods),
            "--suffix",
            "_v2",
            "--color",
            "223344",
            "--output",
            str(combined_ods),
        ],
        cwd=str(tmpdir),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=PARSER_TIMEOUT_SECONDS,
    )
    if proc.returncode != 0:
        return "fail", f"rc={proc.returncode} output={clip(proc.stdout, 400)}"
    if not combined_ods.is_file():
        return "fail", "combined.ods not created"

    with zipfile.ZipFile(combined_ods, "r") as zf:
        names = set(zf.namelist())
        if any("Thumbnails" in n or "ObjectReplacement" in n for n in names):
            return "fail", f"binary entries were not stripped: {sorted(names)}"
        merged_xml = zf.read("content.xml").decode("utf-8")
        if 'table:name="Tests_v2"' not in merged_xml or 'table:name="Timeseries_v2"' not in merged_xml:
            return "fail", "missing appended renamed sheets Tests_v2/Timeseries_v2"
        merged_obj = zf.read("Object 1/content.xml").decode("utf-8")
        if 'table:name="local-table"' in merged_obj:
            return "fail", "local-table was not stripped from Object 1/content.xml"
        if 'loext:label-string="_v2"' not in merged_obj or 'svg:stroke-color="#223344"' not in merged_obj or 'style:name="ch1_v2"' not in merged_obj:
            return "fail", f"unexpected Object 1 chart patch: {clip(merged_obj, 300)}"
        merged_manifest = zf.read("META-INF/manifest.xml").decode("utf-8")
        if "ObjectReplacement" in merged_manifest or "Thumbnails" in merged_manifest:
            return "fail", "manifest still references removed binary entries"

    return "pass", "merged synthetic ODS (Tests_v2/Timeseries_v2, chart _v2/#223344, stripped binaries)"


PARSER_SMOKE_TARGETS: List[Tuple[str, str, Callable[[pathlib.Path, Dict[str, str], Optional[str]], Tuple[str, str]]]] = [
    ("perf_report_parse", "ali-qual-script/nvme_storage_perf/perf_report.py", _parser_perf_report),
    ("summarize_latency", "telcom-qual-scipt/NVMESSD/08_NVMe长时间压力/summarize_latency.py", _parser_summarize_latency),
    ("ezfio_combine_ods", "storage-test-script/performance/ezFIO-MOD/combine.py", _parser_ezfio_combine_ods),
    ("cx6_rdma_selftest", "network-test-script/performance/cx6_rdma_perf/rdma_perf_test.sh", _parser_rdma_selftest),
    ("cx6_rdma_plan", "network-test-script/performance/cx6_rdma_perf/rdma_perf_test.sh", _parser_rdma_plan),
    (
        "cx6_resilient_plan_smoke",
        "network-test-script/pressure/cx6_resilient_stress/controller.py",
        _parser_controller_plan("network-test-script/pressure/cx6_resilient_stress/controller.py", False),
    ),
    (
        "nic_stress_20261106_plan_smoke",
        "telcom-qual-scipt/NIC/20261106_nic_stress_suite/controller.py",
        _parser_controller_plan("telcom-qual-scipt/NIC/20261106_nic_stress_suite/controller.py", True),
    ),
    ("cx6_stream_worker_parsers", "network-test-script/performance/cx6_25g_ethernet_perf/cx6_stream_worker.py", _parser_cx6_stream_worker),
    ("ctc_fio_temp_format", "nvme-test-script/performance/ctc_fio_scripts_v0.4/single_nvme_stress/temp_format.sh", _parser_temp_format),
]


def run_part_c_parser_smoke(bash_path: Optional[str]) -> List[Dict[str, Any]]:
    results: List[Dict[str, Any]] = []
    env = clean_env()
    for name, rel_script, fn in PARSER_SMOKE_TARGETS:
        record: Dict[str, Any] = {
            "name": name,
            "script": rel_script,
            "status": "fail",
            "duration_s": 0.0,
            "detail": "",
        }
        script_path = REPO_ROOT / rel_script
        if not script_path.is_file():
            record["detail"] = f"missing script: {rel_script}"
            results.append(record)
            continue
        t0 = time.monotonic()
        try:
            with tempfile.TemporaryDirectory(prefix=f"sit_ci_parse_{name}_") as tmp:
                status, detail = fn(pathlib.Path(tmp), env, bash_path)
            record["status"] = status
            record["detail"] = detail
        except Exception as exc:
            record["status"] = "fail"
            record["detail"] = f"exception: {exc}"
        record["duration_s"] = round(time.monotonic() - t0, 3)
        results.append(record)
    return results


def summarize_section(items: Sequence[Dict[str, Any]]) -> Dict[str, int]:
    return {
        "total": len(items),
        "passed": sum(1 for item in items if item["status"] == "pass"),
        "failed": sum(1 for item in items if item["status"] == "fail"),
        "skipped": sum(1 for item in items if item["status"] == "skipped"),
    }


def render_markdown_summary(report: Dict[str, Any]) -> str:
    s = report["summary"]
    lines = [
        f"## Unit / CLI / Parser Smoke (`{report['distro']}`)",
        "",
        f"- Overall: **{report['status'].upper()}**",
        f"- Python: `{report['python_version']}` on `{report['platform']}`",
        f"- Bash: `{report['bash_path'] or 'not found'}`",
        "",
        "| Section | Total | Passed | Failed | Skipped |",
        "| --- | ---: | ---: | ---: | ---: |",
        f"| Part A: Unit tests | {s['unit_tests']['total']} | {s['unit_tests']['passed']} | {s['unit_tests']['failed']} | {s['unit_tests']['skipped']} |",
        f"| Part B: CLI smoke | {s['cli_smoke']['total']} | {s['cli_smoke']['passed']} | {s['cli_smoke']['failed']} | {s['cli_smoke']['skipped']} |",
        f"| Part C: Parser smoke | {s['parser_smoke']['total']} | {s['parser_smoke']['passed']} | {s['parser_smoke']['failed']} | {s['parser_smoke']['skipped']} |",
        "",
    ]

    failures = (
        [("unit", x["name"], x["detail"]) for x in report["part_a_unit_tests"] if x["status"] == "fail"]
        + [("cli", f"{x['script']} {' '.join(x['args'])}", x["detail"]) for x in report["part_b_cli_smoke"] if x["status"] == "fail"]
        + [("parser", x["name"], x["detail"]) for x in report["part_c_parser_smoke"] if x["status"] == "fail"]
    )
    if failures:
        lines.append("### Failures")
        lines.append("")
        for section, name, detail in failures:
            one_line = detail.replace("\n", " ")[:240]
            lines.append(f"- `{section}` `{name}`: {one_line}")
        lines.append("")

    skipped_notes = [
        (section, name, detail)
        for section, name, detail in (
            [("unit", x["name"], x["detail"]) for x in report["part_a_unit_tests"] if x["status"] == "skipped"]
            + [("cli", f"{x['script']} {' '.join(x['args'])}", x["detail"]) for x in report["part_b_cli_smoke"] if x["status"] == "skipped"]
            + [("parser", x["name"], x["detail"]) for x in report["part_c_parser_smoke"] if x["status"] == "skipped"]
        )
    ]
    if skipped_notes:
        lines.append("### Skipped")
        lines.append("")
        for section, name, detail in skipped_notes:
            lines.append(f"- `{section}` `{name}`: {detail}")
        lines.append("")

    return "\n".join(lines) + "\n"


def parse_args(argv: Optional[Sequence[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Run explicit offline unit tests, safe CLI smokes, and synthetic parser smokes."
    )
    parser.add_argument(
        "--distro",
        required=True,
        choices=("debian", "fedora"),
        help="Target CI distribution label for the report filename and summary.",
    )
    parser.add_argument(
        "--report-dir",
        default="ci-reports",
        help="Directory to write unit-cli-report-<distro>.json (default: ci-reports).",
    )
    return parser.parse_args(argv)


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = parse_args(argv)
    bash_path = resolve_bash()

    part_a = run_part_a_unit_tests()
    part_b = run_part_b_cli_smoke(bash_path)
    part_c = run_part_c_parser_smoke(bash_path)

    summary = {
        "unit_tests": summarize_section(part_a),
        "cli_smoke": summarize_section(part_b),
        "parser_smoke": summarize_section(part_c),
    }
    total_failed = (
        summary["unit_tests"]["failed"]
        + summary["cli_smoke"]["failed"]
        + summary["parser_smoke"]["failed"]
    )
    overall_status = "pass" if total_failed == 0 else "fail"

    report: Dict[str, Any] = {
        "schema_version": 1,
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "distro": args.distro,
        "platform": sys.platform,
        "python_version": sys.version.split()[0],
        "bash_path": bash_path,
        "status": overall_status,
        "summary": summary,
        "part_a_unit_tests": part_a,
        "part_b_cli_smoke": part_b,
        "part_c_parser_smoke": part_c,
        "excluded_cli_candidates": EXCLUDED_CLI_CANDIDATES,
        "excluded_parser_candidates": EXCLUDED_PARSER_CANDIDATES,
    }

    report_dir = pathlib.Path(args.report_dir)
    report_dir.mkdir(parents=True, exist_ok=True)
    report_path = report_dir / f"unit-cli-report-{args.distro}.json"
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    md = render_markdown_summary(report)
    step_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if step_summary:
        with open(step_summary, "a", encoding="utf-8") as fh:
            fh.write(md)

    print(md, end="")
    print(f"Report written to {report_path}")
    return 0 if overall_status == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
