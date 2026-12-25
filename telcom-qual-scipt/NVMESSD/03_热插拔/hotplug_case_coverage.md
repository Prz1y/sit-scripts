
# CTC 6.4T hotplug coverage — v3.5.3

Specification: `SSD测试项`, rows 59–66 of `天翼云SSD&HDD测试用例6.4T_V1.7_20251125.xlsx`. The manual slot order must reflect the actual chassis; powercycle does not move a drive between physical slots. `--loops` is the count per selected device. R065 has two phases, each with that count.

| Case | Implemented flow | Interval | IO / verification |
|---|---|---|---|
| R059 | Kernel, violent, no IO, fast | 3 s | 10 GB ext4 p1, remaining p2; 1000 MiB file and MD5 before/after |
| R060 | Kernel, violent, no IO, slow | 30 s | Same MD5 flow; optional vendor FDM collector |
| R061 | Kernel, violent, IO, slow | 30 s | Target p2 sequential 50/50 read/write; neighbor IO throughout hotplug |
| R062 | Kernel, notified, no IO, fast | 3 s | Logical unload, physical-removal observation, reidentification and MD5 |
| R063 | Kernel, notified, no IO, slow | 30 s | Same notified flow with the longer interval |
| R064 | Kernel, notified, IO, slow | 30 s | Target p2 filesystem sequential write; neighbor IO throughout hotplug |
| R065 | User space, no IO | 10 s | Runner-managed VFIO rebinding; separate explicit NVMe/VFIO/NVMe switching phase |
| R066 | User space, IO | 10 s | Selected-BDF VFIO binding; specified SPDK randrw before removal and full 600 s after reinsertion |

`--operation manual` retains the physical workflow. Violent/manual never writes slot power. Notified/manual writes 0 for logical unload, then waits for physical removal; physical reinsertion does not write 1. `--operation powercycle` uses the same result structure and checks, with `ExecutionMethod=slot_power`; it operates actual slot power without physical prompts. Hardware appearance, connector condition, LED observations and BMC web observations require the field workflow. Raw command and timing records preserve the actual operation.

## Slot-power correction and measured scope

The v3.2 smoke batch on 2026-10-29 changed `pciehp_poll_mode` from N to Y while the driver had IRQ workers and no polling worker. Its first R059 power-off request blocked in `pciehp_sysfs_disable_slot`; R060–R066 were not reached. v3.3 added bounded caller waiting but did not remove that cause. The old blocked request was recovered on the selected port, the original link-control state was restored, and no host reboot was needed.

v3.4 preserves the driver's initialization mode, records its mode/workers, and rejects polling mode without a polling worker. It separately waits for actual power=0/1 after the write returns. The dwell starts only after actual power-off and target disappearance; the slot must still be off before power-on. The shared power helper is defined before the user-space dispatcher. Batch children receive the operation once.

Actual v3.4 smoke results on host 10.8.149.134, CTC CTCU43A216T400 6.40 TB, SN 100301028269100003, BDF 0000:6d:00.0, slot 29:

| Case | Verified off | Power-on requested | Completed | Result |
|---|---|---|---|---|
| R059, one cycle | 2026-10-29 13:50:59 +08:00 | 13:51:02 +08:00 | 13:51:13 +08:00 | PASS; MD5 match, 32GT/s x4 |
| R063, one cycle | 2026-10-29 13:52:00 +08:00 | 13:52:30 +08:00 | 13:52:57 +08:00 | PASS; MD5 match, 32GT/s x4 |

Both v3.4 runs used that revision's main script and module with recorded matching local/remote SHA-256. After the second run: all four CTC serials were present, slot29 power=1, `pciehp_poll_mode=N`, and no task was waiting in `pciehp_sysfs_*`. These are power-call regression smoke results, not ten-cycle coverage of every slot or hardware validation of all eight cases. Raw evidence and the correction report are under `6.4T/_模拟试跑/power_call_fix_20261029_133504/`.

v3.5 removes RPM installation, vendor status calls and vendor setup-file renaming. It records the original driver and actual SN, binds only selected BDFs, rechecks SN after insertion, and restores the original driver at exit. R065 automatic rebinding is performed by the runner and is logged as `script_sysfs`.

R066 automatic slot power needs physical power-off before the old VFIO owner exits. The runner pauses only the selected port's `pciehp` service, controls the hardware power bit, holds power off for ten seconds, powers on, stops its old SPDK process, removes/rescans the selected function and restores `pciehp`. Its manual mode uses physical link observations with normal hotplug handling. SPDK runs under a PTY so actual completed IOPS are captured before removal and after insertion. The restarted IO keeps the full `-t 600`.

## Remaining case evidence

Kernel rounds retain target SMART/NVMe logs, negotiated link, MD5, all-drive inventory, dmesg and BMC SEL. IO cases retain owned-process results and per-neighbor checks. User-space phases retain driver transitions, SN checks, dmesg, SEL and new `/var/crash` entries. PASS/FAIL remains the result format; collected raw logs and field observations remain available for case review.

Vendor RPM/setup tools are not prerequisites for v3.5. The CTC host has SPDK v26.05 at `/root/spdk/build/bin/spdk_nvme_perf`, with 1024 MB hugepages on NUMA node 2. Native R065/R066 regression evidence is under `6.4T/_模拟试跑/R065_R066_native_20261029_142548/`. R060 retains BMC SEL by default and records an absent optional FDM collector explicitly; collecting the site's FDM-specific log still requires its executable collector. No physical insertion/removal, LED, BMC web or connector-appearance observation is claimed by powercycle smoke tests. The reuse source, prior evidence and workbook results are preserved.

## Native-binding regression — 2026-10-29

Both final v3.5 cases ran on SN 100301028269100003 / slot29 with matching deployed source hashes. R065 completed one cycle in each of auto_bind and manual_switch: 2 PASS, exit 0, finished 15:13:44 +08:00. R066 completed one IO/powercycle round: power verified off at 15:01:14 and on at 15:01:24; pre-removal periodic IO reached 1,465,328 IOPS. The restarted -t 600 run ended with Total=1023380.79 IOPS, 600 positive periodic samples, exit 0; the case runner finished at 15:11:38 +08:00. All four disks were present in the kernel driver afterward. The earlier sysfs/VFIO delay and automatic-power-on failures are retained as separate diagnostic attempts. This is single-round regression coverage, not the complete ten-round/all-slot matrix.

v3.5.1 changes result labels from `powercycle` to `slot_power` while keeping the CLI operation, hardware actions, IO parameters and verdict checks unchanged. The preserved v3.5 logs retain their original labels. No additional hardware run is attributed to this presentation-only revision.

## Kernel batch corrections — 2026-10-30

v3.5.2 corrects three execution issues found in the six-case batch: R060 incorrectly failed when its optional FDM collector was absent; R061 rejected valid fio JSON because fio 3.29 prepended its stop-signal diagnostic; R064 used an undefined 100% file size in an empty filesystem and scanned only namespace names ending in n1. R064 now sizes the IO file from available filesystem bytes, verifies owned-fio IO before removal, and follows the returning serial across namespace-name changes. Actual job errors, zero completed IO, unknown JSON preambles and missing evidence remain failures. Interrupted-cycle reports retain their specific reason. The launcher also handles its symlinked installation when recording the result path. Regression results are recorded separately from the original failed batch.

v3.5.3 completes namespace-name support in CLI validation. The first v3.5.2 R064 smoke completed four PASS rounds; the following R061 was rejected at its n1-only argument check before device operations. That attempt is retained under Repair_20261030_093719/Smoke. The corrected build is verified as a continuous three-case sequence in a separate result root.
