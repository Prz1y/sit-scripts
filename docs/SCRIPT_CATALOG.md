# Script catalog

Select the test by its purpose. Deploy packages with their relative directories, profiles and helper files. Historical versions and case evidence are identified in the linked package guides. [Authorship, copyright and project scope](SCRIPT_SOURCES.md) are indexed separately. For automated Debian and Fedora validation, see [linux-ci.yml](../.github/workflows/linux-ci.yml) and the [Linux CI scripts guide](../.github/scripts/README.md).

## Memory

The [memory usage guide](../memory-test-script/readme.md) (LF-only) covers the standalone pressure and STREAM wrappers, plus the Sangfor ECC workflow.

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| Individual Linux memory pressure tests | [memtester](../memory-test-script/pressure/Memtester_Stress_Test_Linux_HE.sh), [stressapptest](../memory-test-script/pressure/Stressapptest_Stress_Test_Linux.sh) | Standalone case wrappers for the named pressure tool and log collection. |
| Supervised memory pressure | [memory_pressure_linux](../memory-test-script/pressure/memory_pressure_linux/), [launch.sh](../memory-test-script/pressure/memory_pressure_linux/launch.sh), [guide](../memory-test-script/pressure/memory_pressure_linux/README.repository.md) | Integration for memtester, stressapptest and ECC; includes bundled source archives, an ECC copy and an example target file. Current checkout has 24 `SHA256SUMS` mismatches (19 CRLF-only + 5 content diffs: `tools/eccmem/readme.md` and 4 `#!/usr/bin/env python3` modules) and 2 missing entries. |
| ECC and memory mapping | [Sangfor ECC wrapper](../memory-test-script/ecc/eccmem%28Sangfor%29_12h_test.sh), [eccmem suite](../memory-test-script/ecc/common-all-all-server-hw-eccmem/), [memscan check](../memory-test-script/ecc/test_memscan.py), [memmap notes](../memory-test-script/ecc/eccmem_memmap_notes.md) | Keep `test_memscan.py` beside the eccmem directory; it is **live-hardware only** (excluded from CI discovery). Build the kernel module against matching kernel headers as described in the [eccmem guide](../memory-test-script/ecc/common-all-all-server-hw-eccmem/readme.md). |
| Hygon STREAM bandwidth and latency | [hygon-stream](../memory-test-script/performance/hygon-stream/), [30-run wrapper](../memory-test-script/performance/stream_30runs.sh) | `run.sh`, socket and core placement variants, GCC/OpenCC source, and latency helper. Launchers use `getopts` `-h` (not `--help`). Supply the executables required by the selected workload. |
| Processor-specific STREAM | [PC-PERF-Stream V1.10](../memory-test-script/performance/pc_perf_stream_v1.10/), [run.py](../memory-test-script/performance/pc_perf_stream_v1.10/run.py) | Hygon STREAM runner and source. Its Open64 toolchain and prebuilt STREAM executables are external. |
| STREAM and Intel MLC | [perf_intel_mlc](../memory-test-script/performance/perf_intel_mlc/), [MLC latency runner](../memory-test-script/performance/perf_intel_mlc/run_lat_mlc_tests.sh) | V15 wrappers (`#!/bin/bash`) and bundled STREAM source. Supply the Intel MLC executable separately. |
| Tianyi Cloud DDR5 qualification | [ctyun_ddr5_mem_suite](../memory-test-script/qualification/ctyun_ddr5_mem_suite/) | System/DIMM inventory, Redfish, 48-hour pressure and performance; includes `yum`/`dnf`/`apt-get` and `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallbacks. [Performance setup](../memory-test-script/qualification/ctyun_ddr5_mem_suite/setup_perf_env.sh) covers STREAM, lmbench and Intel MLC. |
| Hygon memory AVL and certification | [AVL environment](../memory-test-script/qualification/hygon_avl_memory/avl-environment/), [HygonMemCert wrappers](../memory-test-script/qualification/hygon_avl_memory/hygonmemcert_wrappers/) | AVL pressure, STREAM and latency evidence. Certification uses a separately supplied HygonMemCert package and license. |
| Memory errors across reboot cycles | [mem_reboot_v4.sh](../memory-test-script/stability/mem_reboot_v4.sh) | Reboot-cycle script with `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback; consult its target configuration and checks. |

## NVMe SSD

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| NVMe functions | [Functional scripts](../nvme-test-script/functional%20test%20script/) | Firmware up/down, OS visibility, drive and log queries, hotplug, secure erase and physical slot power. |
| Link reset and slot-power recovery | [ctc_nvme_link_reset](../nvme-test-script/reliability/ctc_nvme_link_reset/), [guide](../nvme-test-script/reliability/ctc_nvme_link_reset/README.md) | Compatibility wrapper, Python runner (with `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback), slot-power helper and offline tests. |
| CTC single-device qualification | [ctc_nvme_cloud_qual_suite](../nvme-test-script/qualification/ctc_nvme_cloud_qual_suite/), [FIO entry](../nvme-test-script/qualification/ctc_nvme_cloud_qual_suite/nvme_cloud_qual_suite_single.sh), [companion functional cases](../nvme-test-script/qualification/ctc_nvme_cloud_qual_suite/tools/) | Shell/Python performance workflow and separately configurable functional cases (`SITLib/Commcheck.py` includes `/var/log/messages` -> `/var/log/syslog` -> `journalctl` fallback). |
| CTC device performance and stress | [ctc_fio_scripts_v0.4](../nvme-test-script/performance/ctc_fio_scripts_v0.4/) | Single-drive and parallel raw-device FIO, single-NVMe stress (with log fallback), result filtering and plotting. |
| JEDEC 219 workloads | [ctc_jedec219_fio](../nvme-test-script/performance/ctc_jedec219_fio/) | Individual-device and parallel-drive launchers. |
| SNIA SSS PTS performance | [nvme_snia_sss_pts_test_suite](../nvme-test-script/nvme_snia_sss_pts_test_suite/) | FIO preconditioning, performance matrix and reporting. Requires interactive uppercase `ERASE` confirmation (no `--force` CLI flag). |
| NUMA-bound FIO performance | [NVMe SSD FIO benchmark](../nvme-test-script/performance/ssd-fioprf-fornvme-4krrw-128ksrw-latency-test.sh) | Sequential and random I/O with explicit NUMA placement. |
| SPDK performance and CPU placement | [spdk](../nvme-test-script/spdk/) | `spdk_perf_multi.sh` (LF-only, `--help`) for Hygon 7493, `run_spdk_perf.sh` for target workloads and `nvme_bindcpucore_spdk.sh` for CPU placement. Uses a separately built `spdk_nvme_perf`. |
| Diagnostics and stall evidence | [nvmenuma.sh](../nvme-test-script/diagnostics/nvmenuma.sh), [stall capture](../nvme-test-script/diagnostics/stall_collect_20261014.sh) | PCIe/NUMA inventory and case-specific read-only P7A40 stall collection. |

## HDD, SATA/SAS and shared disk I/O

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| Cross-platform device benchmarks | [ezFIO-MOD](../storage-test-script/performance/ezFIO-MOD/) | Linux Python and Windows PowerShell/batch entries, spreadsheet template and result combiner. `combine.py` uses `python3` (Python 3 UTF-8 ODS merge fix) and requires all 5 flags (`--source`, `--append`, `--suffix`, `--color`, `--output`). Uses FIO. |
| FIO performance and latency | [latency sweep](../storage-test-script/performance/disk_latency_sweep.sh), [HDD 1024K/4K](../storage-test-script/performance/hd-fioprf-1024ksqrw-4krdQD32.sh), [HDD 128K/4K](../storage-test-script/performance/hd-fioprf-128k-4k-prf.sh), [SSD random/sequential](../storage-test-script/performance/ssd-fioprf-4krrw-128ksrw-latency-test.sh) | Shared latency sweep supports SATA/SAS-style block names and NVMe namespaces (with `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback). Dedicated HDD and SSD workload profiles keep their own parameters. |
| Drive pressure | [targeted I/O](../storage-test-script/pressure/IO_Stress.sh), [single FIO pass](../storage-test-script/pressure/fio_simple_stress.sh), [48-hour FIO](../storage-test-script/pressure/fio_stress_48h.sh), [combined RAID SSD pressure](../storage-test-script/pressure/stress_fio_merged_48h.sh) | Preserves the MR9560-8i RAID target of the combined SSD run (`stress_fio_merged_48h.sh` includes log fallback and defaults to `DATA_DISK="sda"` — verify target disk before running). |
| SATA/SAS hotplug | [sata_sas_hotplug](../storage-test-script/hotplug/sata_sas_hotplug/) | Hotplug workflow and its deployment guide. |
| HDD secure erase | [hdd_secure_erase_verifier.sh](../storage-test-script/secure_erase/hdd_secure_erase_verifier.sh) | Erase verification and terminal logging for the selected HDD. |

## Network and DPU

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| CX6 Lx Ethernet throughput | [cx6_25g_ethernet_perf](../network-test-script/performance/cx6_25g_ethernet_perf/), [guide](../network-test-script/performance/cx6_25g_ethernet_perf/README_CX6.md) | Hygon 7447N, ConnectX-6 Lx 25 GbE, role-based tuning and throughput profiles (default `cx6_25g.conf`; `apt-get`/`dnf`/`yum` hints). The preserved `nic_perf_test.sh` lives in [ethernet_perf](../network-test-script/qualification/nic_qual_scripts/ethernet_perf/nic_perf_test.sh). The build wrapper uses netperf source. |
| CX6 RDMA performance | [cx6_rdma_perf](../network-test-script/performance/cx6_rdma_perf/), [guide](../network-test-script/performance/cx6_rdma_perf/README.md) | RDMA bandwidth and latency. Consult the test-pair configuration before deployment. |
| CX7 HCA and CX6 Dx platform tuning | [ConnectX-7 HCA](../network-test-script/Performance%20Test%20for%20ConnectX-7%20HCA%20on%20Hygon%2074xx%20cpus/), [ConnectX-6 Dx](../network-test-script/Performance%20Tuning%20for%20ConnectX-6%20Dx%20on%20Hygon%2074xx%20cpus/) | Hygon 74xx-specific RDMA/iperf (`HCA_iperf_stress.sh` supports `apt-get`/`dnf`/`yum`) and paired A/B tuning. The Dx directory includes deprecated references. |
| CX6 resilience and throughput under pressure | [cx6_resilient_stress](../network-test-script/pressure/cx6_resilient_stress/), [nic_stress.sh](../network-test-script/pressure/cx6_resilient_stress/nic_stress.sh) | Controller, peer agent, profiles, libraries and fault-validation code from one version. |
| NetSwift RP1000 4-port qualification | [netswift_rp1000_4p](../network-test-script/qualification/netswift_rp1000_4p/), [netperf launcher](../network-test-script/qualification/netswift_rp1000_4p/netperf/nic_perf_test_rp1000_4p.sh), [stress guide](../network-test-script/qualification/netswift_rp1000_4p/stress/README.md), [rp1000_controller.py](../network-test-script/qualification/netswift_rp1000_4p/stress/rp1000_controller.py) | RP1000 multiport 10 GbE performance, physical port stress (OS-only / IPv6 wrapper `rp1000_controller.py` alongside `nic_stress.sh`; pass `--profile` explicitly if invoking `controller.py`) and bonding. |
| Tianyi Cloud NIC functions | [nic_qual_scripts](../network-test-script/qualification/nic_qual_scripts/) | Firmware, Ethernet performance (`apt-get`/`dnf`/`yum` hints), port pressure, bonding (no `collect_evidence*.py` helpers), cable/port checks, Redfish and tuning. Each case directory carries its relevant helpers. |
| DPU NIC hotplug | [dpu_nic_hotplug](../network-test-script/hotplug/dpu_nic_hotplug/) | Multi-card hotplug stress and configuration checks. |
| Inventory and IRQ affinity | [nic-info.sh](../network-test-script/diagnostics/nic-info.sh), [irq_affinity](../network-test-script/diagnostics/irq_affinity/) | NIC inventory plus Mellanox IRQ display and CPU-list helpers. |
| Driver installation reference | [notes](../network-test-script/notes/) | MLNX_OFED notes for CTYOS. |

## Server platform

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| BMC power and sensor monitoring | [conditional power-on](../universal-script/bmc/bmc_power_on.sh), [periodic IPMI power-on](../universal-script/bmc/ipmi_periodic_poweron.sh), [AC cycle guardian](../universal-script/bmc/ipmi_ac_guardian.py), [sensor sampling](../universal-script/bmc/getsensor_v1.2.sh) | Supply the BMC address, expected target identity, and credentials as specified by the individual script. |
| System diagnostics | [kernel header collection](../universal-script/diagnostics/collect_kernel_headers_minimal.sh), [system logs](../universal-script/diagnostics/collect_system_logs.sh), [PPU monitoring](../universal-script/diagnostics/collect_ppu_monitor.sh) | Header preparation, dmesg/messages/MCE collection and `ppudbg` monitoring. |
| Log maintenance | [os-log-clean.sh](../universal-script/maintenance/os-log-clean.sh) | System log cleanup. |
| Whole-system pressure | [LTP](../universal-script/pressure/ltp_stress_server.sh), [stress-ng](../universal-script/pressure/stress-ng.sh), [CPU, memory and NVMe](../universal-script/pressure/stress_fio_all.sh) | LTP, stress-ng and combined host/I/O workloads. |
| Reboot-cycle qualification | [ctyun_reboot_cycle](../universal-script/stability/ctyun_reboot_cycle/) | Separate encryption-card and recovered source layouts with `/var/log/messages` -> `/var/log/syslog` -> `journalctl` fallback (retains known vendor bugs in `ctyun_system_check.sh`). The packaged Tianyi Cloud v1.8 programs are in the RAID/HDD archive below. |
| Cross-socket interconnect stability | [xgmi_link_stability](../universal-script/interconnect/xgmi_link_stability/), [guide](../universal-script/interconnect/xgmi_link_stability/README.md) | xGMI remote-NUMA pressure using stressapptest with `/var/log/messages` -> `/var/log/syslog` -> `journalctl` fallback. Supply `SITLib/stressapptest-1.0.9.tar` (not bundled in the repo). |
| Cryptographic card API validation | [crypto_card_sdf_api_suite](../universal-script/crypto_card_sdf_api_suite/), [launcher](../universal-script/crypto_card_sdf_api_suite/run_api_suite.sh) | CSM SDF case runner and C source. Uses the device-side SDF library. |

## Alibaba qualification

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| Crash dump verification | [kdump_auto_test](../ali-qual-script/kdump_auto_test/) | kdump triggering and evidence collection. `kdump_auto_test.py` defers `kdump_test.log` creation until after `parse_args()`. |
| 7×24 system pressure | [mixed_pressure_7x24](../ali-qual-script/mixed_pressure_7x24/), [guide](../ali-qual-script/mixed_pressure_7x24/mixed_pressure_7x24_usage.md) | Mixed long-duration workloads with an example configuration (`mixed_pressure_7x24.sh` is LF-only; `--help` prints usage and exits `1`). |
| NVMe bay order and driver checks | [nvme_ssd_test_tools](../ali-qual-script/nvme_ssd_test_tools/) | Semi-automatic and scripted bay identification and compatibility evidence. |
| Bare NVMe device performance | [nvme_storage_perf](../ali-qual-script/nvme_storage_perf/), [guide](../ali-qual-script/nvme_storage_perf/README.md) | Single- and multi-device FIO, NUMA controls and XLSX reporting. |
| Ext4 performance and stability | [nvme_on_ext4_tool_v2.3](../ali-qual-script/storage_stack/nvme_on_ext4_tool_v2.3/) | Case/config variants, reference baselines and runner/parser. `scripts/run_test.py` and `scripts/parse_result.py` use Python 2 syntax (frozen). Obtain the original package tools separately. |
| Pangu recordstoreperf | [pangu_recordstoreperf_scripts](../ali-qual-script/storage_stack/pangu_recordstoreperf_scripts/) | Random read and single/parallel workload orchestration with configuration trees. The `recordstoreperf` executable is external. |
| USSFS and SPDK | [ussfs_spdk_perf_stability](../ali-qual-script/storage_stack/ussfs_spdk_perf_stability/) | Original IEI case, single-drive and multidrive x86/ARM runs, preheating and result parsing. USSFS RPMs are external. `aliResultParseTerse.py` uses Python 2 syntax (frozen). |
| SPECPower sampling | [specpower_sampling](../ali-qual-script/power_measurement/specpower_sampling/) | BMC sampling on the SUT, PTDaemon/laptop sampling on the controller, result collection and template filling. |

## Tianyi Cloud qualification

[Project index](../telcom-qual-scipt/README.md) links the three case areas.

| Purpose | Package and entry points | Dependencies or scope |
| --- | --- | --- |
| NVMe case execution and evidence | [NVMESSD](../telcom-qual-scipt/NVMESSD/), [case index](../telcom-qual-scipt/NVMESSD/README.md) | BMC events, temperature alarms, hotplug, LEDs, firmware, log/SMART, format/erase, stress, SPDK (`07_SPDK环境准备/install_spdk_deps.sh` supports `dnf`/`yum`/Debian `apt-get`) and worksheet helpers. Includes `/var/log/messages` -> `/var/log/syslog` -> `journalctl` fallbacks (`04_点灯`, `07_7.68T实测套件/final_check.py`, `08_NVMe长时间压力`, `10_复用参考_未列为实测/独立上下电`). `10_复用参考_未列为实测` identifies reference scripts (`run_R059_R064_auto.sh` requires staging alongside `03_热插拔/nvme_hotplug_unified_v2.sh`). |
| RAID, HDD and SATA SSD case archive | [RAID-HDD](../telcom-qual-scipt/RAID-HDD/), [case index](../telcom-qual-scipt/RAID-HDD/README.md), [file-level source index](../telcom-qual-scipt/RAID-HDD/SOURCE_INDEX.csv) | Performance, 48-hour stress, reboot/DC/AC, inventory, firmware/driver, RAID functions, supercapacitor, BMC/Redfish and result processing. Archived `history/` entries include work-in-progress and superseded versions. |
| Hygon 7447N / CX6 Lx stress | [20261106_nic_stress_suite](../telcom-qual-scipt/NIC/20261106_nic_stress_suite/), [usage](../telcom-qual-scipt/NIC/20261106_nic_stress_suite/README.md) | v0.2.3 tree with a controller, fixtures, profiles and iperf2; paired ZIPs preserve the distributed versions. |
| Hygon 7447N / CX6 Lx Ethernet performance | [20261111_cx6_ethernet_perf](../telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/), [usage](../telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/README_CX6.md) | Project snapshot, profiles and bundled netperf source. The [later tuning copy](../network-test-script/performance/cx6_25g_ethernet_perf/) has its own profiles. |
| NIC version history and IPv6 development record | [NIC archive](../telcom-qual-scipt/NIC/), [IPv6 plan and evidence](../telcom-qual-scipt/NIC/Hygon_7447N-ConnectX-6_Lx_25GE/20261110_ipv6_development_plan/) | Versioned v0.2.0–v0.2.3 ZIPs and original snapshots. |

## Windows network inventory

[scanner_gui.py](../network-scanner/scanner_gui.py) provides the Windows inventory GUI. [IPScanner.exe](../network-scanner/IPScanner.exe) is the adjacent Windows executable. See the [usage guide](../network-scanner/README.md). Runtime scan output is ignored by Git.

## Agent tools

[handoff.py](../agent-tools/handoff.py) exchanges short, topic-scoped notes between Codex and Antigravity on one Windows workstation. The [usage guide](../agent-tools/README.md) covers sending, receiving and retrieving recent history.

[create_codex_chat.py](../agent-tools/create_codex_chat.py) creates a local Codex desktop conversation from Antigravity, optionally persists a per-thread model and reasoning effort, queues its first message, and opens it in the ChatGPT desktop app. See the [usage guide](../agent-tools/README.md#start-a-codex-desktop-conversation-from-antigravity) for the command and verified desktop version.

## Linux CI

[linux-ci.yml](../.github/workflows/linux-ci.yml) runs parallel Debian and Fedora container jobs on `push` (`main`, `ci/**`), `pull_request`, and `workflow_dispatch`: static checks (`ci_static.py` with `shellcheck -S error`, `bash -n`, `dash -n`, `ast.parse`, `node --check`, SHA-256 manifests, hard Markdown link validation, and `--strict-compat`), offline unit/CLI/parser smokes (`ci_unit_and_cli.py`), and isolated C/tarball builds plus software workload micro-smokes (`ci_build_and_smoke.sh`). See the [Linux CI scripts guide](../.github/scripts/README.md) for CLI options, package lists, coverage, and explicit exclusions.
