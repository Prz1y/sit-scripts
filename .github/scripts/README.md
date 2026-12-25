# Linux CI Scripts

Self-contained Linux CI verification scripts for Debian and Fedora containers, invoked by [linux-ci.yml](../workflows/linux-ci.yml). All three scripts require **zero `.git` metadata** (safe when `actions/checkout@v4` falls back to a REST API tarball in minimal containers), **no credentials**, and **no fixed lab addresses**.

## Purpose and Execution Model

- **Working directory**: Run all commands from the repository root.
- **Test-system impact**: Read-only against repository source trees. Temporary CLI working directories, synthetic parser fixtures, tarball extractions, compiler outputs, and `fio` workload files are created inside temporary directories (`tempfile.TemporaryDirectory()` or `mktemp -d "${TMPDIR:-/tmp}/ci_build_smoke.XXXXXX"`) and removed on exit. Both Python scripts avoid writing bytecode into the repository tree (`ci_static.py` only runs `ast.parse`/`compile()` without importing repo modules, and `ci_unit_and_cli.py` sets `sys.dont_write_bytecode = True` including for in-process `exec_module` calls). Only the JSON report directory (`--report-dir`) and `$GITHUB_STEP_SUMMARY` (when set) are written.
- **Artifacts / Outputs**:
  - `ci_static.py` -> `<report-dir>/static-report-<distro>.json` (`schema_version: 2`)
  - `ci_unit_and_cli.py` -> `<report-dir>/unit-cli-report-<distro>.json` (`schema_version: 1`)
  - `ci_build_and_smoke.sh` -> `<report-dir>/build-smoke-report-<distro>.json` (only when `--report-dir` is supplied)
  - All three scripts append a Markdown summary to `$GITHUB_STEP_SUMMARY` when that environment variable is set.
  - In GitHub Actions, artifacts are uploaded with `if: always()` as `ci-reports-static-unit-<distro>` and `ci-reports-build-smoke-<distro>`.

## Scripts and CLI Options

Defaults below match the current script sources verbatim.

| Script | Entry Command | Options & Defaults | Output Report |
| --- | --- | --- | --- |
| [ci_static.py](ci_static.py) | `python3 .github/scripts/ci_static.py --distro <debian\|fedora> [--report-dir <dir>] [--strict-compat]` | `--distro` (required): `debian` or `fedora`<br>`--report-dir` (optional, default: `ci-reports`)<br>`--strict-compat` (optional flag, default: `false`; exits `1` if any active distro compatibility debt item is detected) | `static-report-<distro>.json` |
| [ci_unit_and_cli.py](ci_unit_and_cli.py) | `python3 .github/scripts/ci_unit_and_cli.py --distro <debian\|fedora> [--report-dir <dir>]` | `--distro` (required): `debian` or `fedora`<br>`--report-dir` (optional, default: `ci-reports`) | `unit-cli-report-<distro>.json` |
| [ci_build_and_smoke.sh](ci_build_and_smoke.sh) | `bash .github/scripts/ci_build_and_smoke.sh --distro <debian\|fedora> [--report-dir <dir>]` | `--distro` (required): `debian` or `fedora`<br>`--report-dir` (optional, no default; writes JSON only when passed)<br>`-h`, `--help`: print usage and exit `0` | `build-smoke-report-<distro>.json` |

### Exit Codes

- `ci_static.py`: `0` when all hard checks pass (including `shellcheck -S error`, `manifests`, and `markdown_links`) and no active compat debt exists when `--strict-compat` is set; `1` otherwise.
- `ci_unit_and_cli.py`: `0` when all Part A/B/C checks pass; `1` if any fail.
- `ci_build_and_smoke.sh`: `0` when all active build and workload smoke checks pass; `1` if any fail; `2` on invalid CLI arguments.

## Required Inputs and Dependencies

All Python scripts use the **Python 3 standard library only** (no `pip` packages required).

### Job 1: `static-and-unit` (`ci_static.py` + `ci_unit_and_cli.py`)

- **Debian (`DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends`)**:
  `bash dash python3 nodejs shellcheck file coreutils tar gzip ca-certificates`
  (`dash` is optional for `ci_static.py` and recommended on Debian to run `dash -n` against `#!/bin/sh` scripts; `shellcheck` runs `shellcheck -S error -e SC1090,SC1091` on active non-manifest-pinned `.sh` files; `nodejs` is used by `ci_static.py` for `node --check` on `.mjs` files and is not required by `ci_unit_and_cli.py`.)
- **Fedora (`dnf install -y --setopt=install_weak_deps=False`)**:
  `bash python3 nodejs ShellCheck file gawk sed grep tar gzip ca-certificates`
  (`coreutils` is intentionally omitted to avoid conflicting with preinstalled `coreutils-single` on minimal Fedora images.)

### Job 2: `build-and-smoke` (`ci_build_and_smoke.sh`)

- **Debian (`DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends`)**:
  `gcc libc6-dev g++ make autoconf automake libaio-dev tar gzip fio stress-ng python3 procps findutils diffutils coreutils ca-certificates`
  (`libc6-dev` is listed explicitly because `gcc` only recommends it under `--no-install-recommends`.)
- **Fedora (`dnf install -y --setopt=install_weak_deps=False`)**:
  `bash gawk sed grep gcc gcc-c++ glibc-devel libgomp make autoconf automake libaio-devel tar gzip fio stress-ng python3 procps-ng findutils diffutils ca-certificates`
  (`coreutils` is omitted to avoid conflicting with `coreutils-single` on minimal Fedora images.)

Note: `stressapptest-1.0.11`, `iperf-2.2.1`, and `netperf-2.7.0` ship pre-generated `configure`/`Makefile.in`, so `autoconf`/`automake` and `libaio-dev`/`libaio-devel` are preventive dependencies. `tar`, `gzip`, and `ca-certificates` are installed before `actions/checkout@v4` in both jobs so REST tarball checkout extraction works reliably in minimal container images.

## Workflow Invocation ([linux-ci.yml](../workflows/linux-ci.yml))

- **Triggers**: `push` (`branches: [main, "ci/**"]`), `pull_request`, and `workflow_dispatch` with inputs:
  - `debian_image` (string, default `'debian:stable'`)
  - `fedora_image` (string, default `'fedora:latest'`)
  - `strict_compat` (boolean, default `true`)
- **Permissions**: `contents: read` (and `persist-credentials: false` on `actions/checkout@v4`).
- **Concurrency**: `group: ${{ github.workflow }}-${{ github.ref }}`, `cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}`.
- **Matrix**: Both jobs run in parallel on `ubuntu-latest` with `fail-fast: false` for `{ distro: debian, image: inputs.debian_image || 'debian:stable' }` and `{ distro: fedora, image: inputs.fedora_image || 'fedora:latest' }`.
- **Shell**: Every `run:` step explicitly sets `shell: bash` and `set -euo pipefail` so Debian never executes workflow blocks under `dash`.
- **Strict compatibility gating**: `STRICT_COMPAT` is set to `${{ github.event_name != 'workflow_dispatch' || inputs.strict_compat == true }}`, so `push` and `pull_request` always pass `--strict-compat`, while `workflow_dispatch` defaults to `true` and can be toggled to `false` manually.
- **Step ordering**:
  - `static-and-unit` installs packages -> checks out repository -> runs `ci_static.py` -> runs `ci_unit_and_cli.py` (still executes if `ci_static.py` fails, as long as install and checkout succeeded and the run was not cancelled) -> uploads `ci-reports-static-unit-${{ matrix.distro }}`.
  - `build-and-smoke` installs packages -> checks out repository -> runs `ci_build_and_smoke.sh` -> uploads `ci-reports-build-smoke-${{ matrix.distro }}`.

## Coverage Details

### 1. [ci_static.py](ci_static.py)

Scans active repository trees (including `.github/scripts/*.py` and `.sh`; excluding `.git/`, `**/history/**`, `network-scanner/`, `agent-tools/`, `__pycache__/`, and `--report-dir` when inside the repo root). Latest verified baseline in WSL Debian with `--strict-compat`: `overall_status="passed"`, `hard_failure_count=0`, `strict_compat_failed=false`, `compat_debt.total_count=0`.

1. **`binaries` (magic-byte exclusion)**: Detects and skips ELF, ZIP (`PK`), GZIP, PDF, BZIP2, XZ, and NUL-byte files from text/shell checks (`20` binaries skipped, including 6 vendor ELF `.sh` binaries in `telcom-qual-scipt/RAID-HDD/` and `telcom-qual-scipt/NIC/20261106_nic_stress_suite/bin/iperf2`).
2. **`bash_n`**: Runs `bash -n` on all active text `.sh` files (`checked=302`, `normalized_count=0`, `failed_count=0`; skips cleanly only if `bash` is absent). If a CRLF `.sh` file ever reappears, syntax is checked on an LF-normalized temp copy while CRLF itself is tracked in compatibility debt.
3. **`shellcheck`**: Runs `shellcheck -S error -e SC1090,SC1091` across all active non-manifest-pinned text `.sh` files (`checked=284`, `normalized_count=0`, `failed_file_count=0`, `error_count=0`; excludes the 3 immutable manifest-pinned trees; skips cleanly only if `shellcheck` is absent).
4. **`dash_n` & bashism scan**: Runs `dash -n` (when `dash` is installed) plus static bashism checks on `#!/bin/sh` scripts (`posix_sh_files=["memory-test-script/performance/hygon-stream/stream_latency.sh"]`, `checked=1`, `failed_count=0`).
5. **`python_ast`**: Runs `ast.parse` and `compile()` on active `.py` files (`checked=141`, `failed_count=0`), allowlisting only the 3 frozen vendor Python 2 scripts (`allowlisted_py2=3`, `allowlisted_py2_passed_unexpectedly=[]`).
6. **`node_check`**: Runs `node --check` on active `.mjs` files (`checked=2`, `failed_count=0`; skips cleanly only if `node` is absent).
7. **`manifests`**: Verifies [SHA256SUMS.txt](../../telcom-qual-scipt/RAID-HDD/SHA256SUMS.txt) (`986/986` entries, including 930 `history/` entries; also verifies `RAID-HDD/.gitattributes` keeps `* -text`), [20261106_nic_stress_suite/MANIFEST.sha256](../../telcom-qual-scipt/NIC/20261106_nic_stress_suite/MANIFEST.sha256) (`31/31`), and [20261111_cx6_ethernet_perf/MANIFEST.sha256](../../telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/MANIFEST.sha256) (`13/13`) — `1030/1030` total.
8. **`markdown_links` (`policy="hard_check"`)**: Validates relative links in active `.md` files (excluding `**/history/**`, external URIs, anchors, and code spans/blocks; URL-decodes paths). Hard-fails on any broken link (`files_checked=229`, `links_checked=1083`, `broken_count=0`).
9. **`compat_debt`**: Tracks active distro compatibility debt across 5 buckets (`crlf_sh`, `yum_dnf_only`, `var_log_messages_only`, `plain_python_shebang`, `posix_sh_bashisms` — all `0`), while recording manifest-pinned trees and frozen Alibaba Py2 files separately under informational fields `compat_debt.immutable_manifest_pinned` and `compat_debt.vendor_py2_frozen`.

### 2. [ci_unit_and_cli.py](ci_unit_and_cli.py)

Sets `sys.dont_write_bytecode = True` at module top level, passes `PYTHONDONTWRITEBYTECODE=1` / `-B` to child processes, and never auto-discovers tests across the repo. Latest verified baseline in WSL Debian (run without `-B`): `rc=0`, zero failures, zero skipped, zero `__pycache__` created.

- **Part A — Explicit offline unit tests (`3/3` suites, `89` tests on Linux)**:
  1. `nvme-test-script/reliability/ctc_nvme_link_reset/tests` (`cwd` = `nvme-test-script/reliability/ctc_nvme_link_reset`) — `19` tests
  2. `network-test-script/pressure/cx6_resilient_stress/validation` (`cwd` = `network-test-script/pressure/cx6_resilient_stress`) — `6` tests
  3. `telcom-qual-scipt/NIC/20261106_nic_stress_suite/tests` (`cwd` = `telcom-qual-scipt/NIC/20261106_nic_stress_suite`) — `64` tests
- **Part B — Source-verified safe CLI smoke (`44/44` checks across 7 active trees, 15s timeout, temp cwd)**:
  - `nvme-test-script` (5): `nvme_link_reset_test.py --help`, `nvme_link_reset_test.sh --help`, `multi_disk_log_filter.sh -h`, `single_disk_traversal_log_filter.sh -h`, `spdk/spdk_perf_multi.sh --help` (`rc=0`)
  - `storage-test-script` (5): `ezfio.py --help`, `combine.py --help`, `fio_stress_48h.sh --help`, `fio_stress_48h.sh --dryrun`, `sata_sas_hotplug_test.sh --help`
  - `memory-test-script` (5): `launch.sh --help`, `memory_suite.py --help`, `run_lat_mlc_tests.sh --help`, `memory_perf_test.sh --help`, `run-avl-pressure.py --help`
  - `network-test-script` (5): `cx6_resilient_stress/controller.py --help`, `cx6_resilient_stress/nic_stress.sh --help`, `cx6_25g_ethernet_perf/cx6_stream_worker.py --help`, `cx6_rdma_perf/rdma_perf_test.sh --help`, `multi_ip_iperf2.py --help`
  - `ali-qual-script` (15): `perf_report.py --help`, `recordstoreperf_tools/run_tests.sh` (`--help`, `--list`, `--list-parallel`), `run_orchestrate.sh --help`, `clean_results.sh --help`, `pack_results.sh --help`, `disk_switch.sh --help`, `env_check.sh --help`, `numa/numa_check.sh --help`, `tools/numa_topo.sh --help`, `tools/case22_data_retention.sh --help`, `tools/pin_hot_threads.sh --help`, `mixed_pressure_7x24/mixed_pressure_7x24.sh --help` (`rc=1`), `kdump_auto_test/kdump_auto_test.py --help` (`rc=0`, `assert_empty_cwd=True`)
  - `telcom-qual-scipt` (6): `nvme_hotplug_unified_v2.sh --help`, `20261111_cx6_ethernet_perf/cx6_stream_worker.py --help`, `RAID-HDD/01_Performance/HDD/hdd_fio_test.sh --help`, `RAID-HDD/01_Performance/SSD/hdd_fio_test.sh --help`, `20261106_nic_stress_suite/controller.py --help`, `20261106_nic_stress_suite/nic_stress.sh --help`
  - `universal-script` (3): `ipmi_ac_guardian.py --help`, `ipmi_periodic_poweron.sh --help`, `collect_kernel_headers_minimal.sh --help`
- **Part C — Offline parser / helper smoke (`9/9` checks using synthetic temp fixtures)**:
  1. `perf_report_parse`: `ali-qual-script/nvme_storage_perf/perf_report.py parse -b <tmp>`
  2. `summarize_latency`: `telcom-qual-scipt/NVMESSD/08_NVMe长时间压力/summarize_latency.py`
  3. `cx6_rdma_selftest`: `rdma_perf_test.sh selftest`
  4. `cx6_rdma_plan`: `rdma_perf_test.sh plan`
  5. `cx6_resilient_plan_smoke`: `cx6_resilient_stress/controller.py plan --mode smoke`
  6. `nic_stress_20261106_plan_smoke`: `20261106_nic_stress_suite/controller.py plan --mode smoke`
  7. `cx6_stream_worker_parsers`: `cx6_stream_worker.py` (`cpu_list`, `TCP_STREAM`, `UDP_STREAM`)
  8. `ctc_fio_temp_format`: `nvme-test-script/performance/ctc_fio_scripts_v0.4/single_nvme_stress/temp_format.sh`
  9. `ezfio_combine_ods`: `storage-test-script/performance/ezFIO-MOD/combine.py` (`linux_only`; merges synthetic `source.ods` + `append.ods` in `tempfile.TemporaryDirectory()`, verifies `Tests_v2`/`Timeseries_v2`, chart XML patches, manifest cleanup, and stripped thumbnails/binary entries)

### 3. [ci_build_and_smoke.sh](ci_build_and_smoke.sh)

Builds and runs 11 active checks inside `mktemp -d` with `EXIT`/`INT`/`TERM` traps cleaning up any spawned `iperf`/`netserver` PIDs and deleting `$WORK_DIR`:

1. `stream_intel_mlc` (`memory-test-script/performance/perf_intel_mlc/STREAM-master/stream.c`) — `-O3 -fopenmp -DSTREAM_ARRAY_SIZE=1000000 -DNTIMES=3`, verifies `Solution Validates`.
2. `stream_hygon_gcc` (`memory-test-script/performance/hygon-stream/gcc/stream.c`) — same flags and check.
3. `stream_hygon_opencc` (`memory-test-script/performance/hygon-stream/opencc/stream.c`) — same flags and check (compiled with `gcc` in CI).
4. `stream_ctyun_ddr5` (`memory-test-script/qualification/ctyun_ddr5_mem_suite/perf_tools/stream.c`) — same flags and check.
5. `stream_pc_perf_v1_10` (`memory-test-script/performance/pc_perf_stream_v1.10/SITLib/stream.c`) — overrides source default `STREAM_ARRAY_SIZE=3600000000` to `1000000` for container memory limits.
6. `memtester_4_3_0` (`memtester-4.3.0.tar.gz`) — patches extracted temp `conf-cc` line 1 with `-fcommon -std=gnu17`, builds with `make`, runs `./memtester 1M 1`, verifies `Done.`.
7. `stressapptest_1_0_11` (`stressapptest-1.0.11.tar.gz`) — `./configure && make -j$(nproc)`, runs `./src/stressapptest -s 2 -M 32 -m 1`, verifies `Status: PASS`.
8. `iperf_2_2_1` (`iperf-2.2.1.tar.gz`) — `./configure && make -j$(nproc)`, runs loopback `127.0.0.1` server on an ephemeral port with `-t 1` client smoke, verifies throughput output, kills server PID.
9. `netperf_2_7_0` (`netperf-2.7.0.tar.gz`) — builds with `CFLAGS='-O2 -fcommon -std=gnu17 -Wno-implicit-function-declaration' ./configure --disable-dependency-tracking && make -j$(nproc)`, runs loopback `netserver -D -L 127.0.0.1 -p <port>` with `netperf -H 127.0.0.1 -p <port> -l 1`, verifies `TCP STREAM TEST`, kills server PID.
10. `stress_ng_micro_smoke` — `stress-ng --cpu 1 --vm 1 --vm-bytes 32M --timeout 2s --metrics-brief`.
11. `fio_micro_smoke` — `fio --name=ci_smoke --filename="$WORK_DIR/fio.bin" --size=16M --rw=randrw --bs=4k --iodepth=1 --numjobs=1 --time_based --runtime=2 --ioengine=psync --direct=0 --output-format=json --output="$WORK_DIR/fio_micro_smoke.json"`, parsed via `python3` to verify `error == 0` and non-zero read/write `io_bytes` (`psync` + `direct=0` + `iodepth=1` avoids container `overlayfs`/`tmpfs` `O_DIRECT`/`libaio` failures and sync-engine iodepth notice output).

#### GCC 14/15+ Compatibility Notes

Verified against GCC 14.2.0 (Debian 13) including `-std=gnu23` probes:
- `stream.c`, `stressapptest-1.0.11`, and `iperf-2.2.1` compile cleanly under `-std=gnu23`.
- `memtester-4.3.0` requires `-fcommon -std=gnu17` (patched only inside the extracted temp directory) to avoid multiple-definition errors on `mword8`/`mword16` and incompatible function-pointer errors under `-std=gnu23`.
- `netperf-2.7.0` requires `-fcommon -std=gnu17 -Wno-implicit-function-declaration` for implicit declarations (`read`, `close`, `sendfile`, `splice`, `sched_setaffinity`) and old-style prototypes rejected by `-std=gnu23`.

## Explicit Exclusions

- **Hardware, firmware, and live host testing**: Physical NVMe/HDD/NIC/BMC/IPMI devices, PCIe hotplug/link resets, RDMA hardware fabrics, live ECC memory injection, and SSH/multi-node tests.
- **Excluded repository trees**: `**/history/**`, `network-scanner/`, `agent-tools/`, `__pycache__/`, and `.git/`.
- **Immutable manifest-pinned trees (`ci_static.py`)**: Excluded from `shellcheck` and active `compat_debt` (checksums are still verified against their manifests, and any legacy findings are surfaced under `compat_debt.immutable_manifest_pinned`):
  - `telcom-qual-scipt/RAID-HDD/` (`* -text` in [.gitattributes](../../telcom-qual-scipt/RAID-HDD/.gitattributes), `SHA256SUMS.txt` 986/986)
  - `telcom-qual-scipt/NIC/20261106_nic_stress_suite/` (`MANIFEST.sha256` 31/31)
  - `telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/` (`MANIFEST.sha256` 13/13)
- **Frozen vendor Python 2 files (`ci_static.py`)**: Allowlisted in `python_ast` and reported under informational `compat_debt.vendor_py2_frozen`:
  - `ali-qual-script/storage_stack/nvme_on_ext4_tool_v2.3/scripts/parse_result.py`
  - `ali-qual-script/storage_stack/nvme_on_ext4_tool_v2.3/scripts/run_test.py`
  - `ali-qual-script/storage_stack/ussfs_spdk_perf_stability/aliResultParseTerse.py`
- **Vendor-closed toolchains & kernel modules (`ci_build_and_smoke.sh`)**:
  - `skipped_vendor_toolchain`: `universal-script/crypto_card_sdf_api_suite/csm_sdf_api_suite_auditfix.c` (requires vendor headers `-I/usr/local/include/qcsm-sdf`, `sdf/*.h`, and `-L/usr/local/lib -lcsmsdf_shared`).
  - `excluded_hardware_or_kernel`: `memory-test-script/ecc/common-all-all-server-hw-eccmem/kkmmap/*.c` and bundled copy `memory-test-script/pressure/memory_pressure_linux/tools/eccmem/kkmmap/*.c` (out-of-tree kernel module `obj-m := kkmmap.o` requiring matching kernel build headers and `/dev` mmap companion).
- **Unsafe or non-portable CLI candidates (`ci_unit_and_cli.py`)**:
  - `memory-test-script/ecc/test_memscan.py` (never auto-discovered; executes live `mem_region.get_memory_region()` and `access_memory.mem_scan()`).
  - `storage-test-script/performance/disk_latency_sweep.sh` (ignores `--help`, proceeds to `fio`/`lsblk`/`mkdir ./fio_results`).
  - `telcom-qual-scipt/NVMESSD/05_NVMe功能测试/03_日志与SMART/nvme_get_log_test.sh` and `nvme-test-script/functional test script/nvme_log_query_test.sh` (ignore `--help`, create log dir, call `nvme`).
  - `nvme-test-script/diagnostics/stall_collect_20261014.sh` (no `--help` handler; writes `/tmp` archive and reads `journalctl`/`dmesg`/`lspci`).
  - `universal-script/stability/ctyun_reboot_cycle/*/ctyun_cycle_launch.sh` (executes `dmidecode` at top level before argument parsing).
  - `network-test-script/qualification/nic_qual_scripts/fw_upgrade_control/fw_test_control.sh` (requires credential env vars and invokes SSH commands).
- **Non-portable parser candidates (`ci_unit_and_cli.py`)**:
  - `telcom-qual-scipt/RAID-HDD/02_Stress48h/analyze_stress.py`, `telcom-qual-scipt/RAID-HDD/02_Stress48h/check_stress_evidence.py` (hardcoded local Windows paths at top level).
  - `ali-qual-script/power_measurement/specpower_sampling/controller/fill_template.py` (requires third-party `openpyxl`).
  - `nvme-test-script/qualification/ctc_nvme_cloud_qual_suite/nvme_fio_engine.py` (requires third-party `pandas`).
  - `telcom-qual-scipt/NVMESSD/09_7.68T结果整理辅助/*.mjs` (requires `@oai/artifact-tool` and hardcoded local xlsx paths).
- **Vendor binary files (`ci_static.py`)**: 20 magic-byte binaries skipped from text/shell validation (including 6 vendor ELF `.sh` binaries in `telcom-qual-scipt/RAID-HDD/` and `telcom-qual-scipt/NIC/20261106_nic_stress_suite/bin/iperf2`).

## Compatibility Debt Status

Active compatibility debt is now **`0`** across all 5 active buckets (passing `--strict-compat` in WSL Debian with `rc=0`), following Wave-1 remediation of CRLF `.sh` files, `#!/bin/sh` bashisms, plain `python` shebangs, `yum`/`dnf`-only scripts, `/var/log/messages`-only scripts, the `ezFIO-MOD/combine.py` Python 3 ODS bug, `kdump_auto_test.py` import-time logging, the broken Markdown link in `README_CX6.md:87`, and all 32 `shellcheck -S error` files (60 errors).

| Bucket | Active Count | Informational (Pinned / Frozen) |
| --- | --- | --- |
| `crlf_sh` | 0 | 0 |
| `yum_dnf_only` | 0 | 2 (`telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/nic_perf_test{,_cx6}.sh`) |
| `var_log_messages_only` | 0 | 0 |
| `plain_python_shebang` | 0 | 1 (`ali-qual-script/storage_stack/ussfs_spdk_perf_stability/aliResultParseTerse.py`) |
| `posix_sh_bashisms` | 0 | 0 |
| `py2_allowlist` | — | 3 (frozen Alibaba vendor Python 2 scripts) |

`markdown_links` is now a hard check (`0` broken links across `229` active `.md` files / `1083` links).

## Local Usage Examples

Run from the repository root:

```bash
# Static validation (normal mode)
python3 .github/scripts/ci_static.py --distro debian --report-dir ci-reports

# Static validation (strict mode, matches CI push/PR gating)
python3 .github/scripts/ci_static.py --distro fedora --report-dir ci-reports --strict-compat

# Offline unit tests, safe CLI smokes, and synthetic parser smokes
python3 .github/scripts/ci_unit_and_cli.py --distro debian --report-dir ci-reports

# C source/tarball builds and software workload micro-smokes
bash .github/scripts/ci_build_and_smoke.sh --distro debian --report-dir ci-reports
```
