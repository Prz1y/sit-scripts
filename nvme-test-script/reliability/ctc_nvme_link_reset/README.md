# R123 NVMe Link Reset

This adaptation retains the mixed-IO, slot off/on, reidentification, link/SMART,
and sequential-write workflow of the existing independent-power scripts. The
bounded `slot_power_write` function is reused from the project's hotplug v3.5.3
runner. The original scripts and `ctyun_reboot_script_v1.8` remain source assets.
The CTY launcher's `ac`, `dc`, and `reboot` modes do not implement this case.

Defaults: **500 complete cycles per explicitly selected serial**, 128 KiB,
libaio, direct=1, QD128, one fio job per disk. Selected disks run fio concurrently;
their slot-power requests are issued individually. Before cycling, each disk gets
two complete sequential fills. Each round performs 70/30 random read/write for
30 seconds, slot off/on with a measured 5-second off interval, reidentification
by serial, link/SMART checks, a 30-second random verification read, and a
300-second sequential write. Both returned device names and commands are saved.
An NVMe namespace need not be a multiple of 128 KiB. The main workloads use
the complete aligned 128-KiB range; each full fill also writes the remaining
512-byte sectors in a separate tail job. Those sectors are read and verified
after every power cycle. The tail size and offset are explicit in the job files;
neither full-fill pass is credited until its main and tail writes finish.

All writing phases use fio `verify=pattern`, `verify_pattern=0x5aa5c33c%o`.
The offset pattern survives independent fio invocations and detects data/offset
miscompares without depending on a previous fio process's private header seed.
The mixed job enables continuous verification with `do_verify=1` and a 4096-block
verification backlog; fio's extra verification reads are retained in its output.
The separate random verification read happens before the recovery sequential
write can replace data. This is a Link Reset integrity check; it is not a proof
of persistence of newly acknowledged, unique write payloads after power loss.
Reference: [fio verification documentation](https://fio.readthedocs.io/en/latest/fio_doc.html#verification).

## Invocation

Only root on Linux can inspect/run this tool. Explicit host serial, model and
NVMe serials are mandatory. No device list is inferred from all attached disks.

```bash
bash nvme_link_reset_test.sh --dry-run \
  --expect-host-serial HOST_SERIAL \
  --expect-model 'CTC CTCU43A216T400' \
  --serials SERIAL1,SERIAL2 \
  --output /root/ctc_linkreset/dryrun_TIMESTAMP
```

`--dry-run` is the default. It reads live identities, topology, occupancy,
PCIe negotiation, SMART and driver policy, and calls `fio --parse-only` for
every phase. It writes only evidence files. It does not write a namespace or a
slot-power interface. Its preflight report lists any execution blockers.

For a real smoke test use a new result root, `--execute --smoke`, and one serial.
Smoke fills/verifies only 64 MiB and runs one short cycle. It is labelled as smoke
throughout and is excluded from formal cycle coverage.

For the formal run use a new result root and replace `--dry-run` with `--execute`.
Run under tmux, with the full command and console output saved in that result
root. `--rounds 500` is the default. Use `--resume` with identical arguments and
the original output root to continue after the last batch in which **all**
selected serials completed their round. Resume retains the previous attempts
and repeats both full fills before continuing; an interrupted batch is rerun.

## Execution and evidence

- Mounted devices, holders, swap, open target handles, other active storage or
  system stress tests,
  shared slot-power domains, duplicate/missing serials, unexpected host/model,
  and inconsistent pciehp initialization block execution.
- Active iperf is recorded as a concurrent network workload and does not block
  this NVMe slot-power test. No extra option or approval is required. The legacy
  `--allow-concurrent-network` option is accepted as a no-op for compatibility.
  Target namespace occupancy and slot topology checks still apply. No existing
  test process is killed or restarted.
- The driver policy is read, not changed. There is no PCI rescan, driver rebinding,
  host reboot, BMC power operation, partitioning, formatting, or OS-disk probe
  that writes data. A selected test namespace is fully overwritten on execution.
- Command arguments, full stdout/stderr, exit codes, timestamps, fio JSON and
  the unchanged boot ID are retained. Logs and SEL are captured without clearing
  them, so a concurrent test's evidence is preserved. OS/BMC log review remains
  required before a formal verdict is entered in Excel.
- The target fio is interrupted as soon as its slot-power write is acknowledged,
  while the helper continues to verify actual power-off and the required dwell.
  It is not left issuing requests against an already removed namespace.
- fio EIO/ENXIO/ENODEV/ENOSPC is tolerated only in the deliberately interrupted mixed phase,
  after the runner has measured positive read/write progress and requested power
  off. Verification failures, a missing device, a degraded link, incomplete fills,
  or errors in other phases stop the attempt. Only owned fio groups are signalled.
  These offline-device errors do not waive a verification error (EILSEQ=84).
  fio 3.29 exits with 128 when its signal handler terminates a workload. This is
  accepted only for a fio group this runner actually interrupted in the cut
  window, together with its independently validated JSON result.
- Power-write timeout stops the run. The reused helper cancels a late power-off
  request by restoring power if that blocked request eventually returns. No
  duplicate power request or automatic chassis reboot is issued on that path.
- `events.jsonl` is append-only. Each launch gets a new attempt directory.
  `ROUND_COMMITTED` is the completion counter; `COMPLETED` means execution is
  complete, with final OS/BMC log review pending. A launch or dry run is not a PASS.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_link_reset_test.sh](nvme_link_reset_test.sh) | Shell launcher (`exec python3 nvme_link_reset_test.py "$@"`) | Primary entry point; see Invocation above. |
| [nvme_link_reset_test.py](nvme_link_reset_test.py) | Core Python 3 runner (`--dry-run` default, `--execute`, `--smoke`, `--resume`; captures `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager`). | Invoked by `nvme_link_reset_test.sh`. |
| [slot_power_control.sh](slot_power_control.sh) | Bounded `slot_power_write` helper reused from hotplug v3.5.3. | Called by `nvme_link_reset_test.py` with `0|1 <sysfs_power_path> <evidence_dir> <label>`. |
| [link_reset-251128.sh](link_reset-251128.sh) | Legacy shell reference script (updated with `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback and SC2068 array quoting). | Reference only; known typos `$nvmerate` (vs `$nvmeRate`) and `--time_base` (vs `--time_based`) are retained unedited. |
| [SHA256SUMS.txt](SHA256SUMS.txt) | Original checksum record for this package. | Preserve alongside source files. |

## Subdirectories

- [Link Reset offline tests](tests/README.md) (run `python3 -m unittest discover -s tests`)

The February reference has 100 rounds (0..99) for 24 disks in
`自动化/20260128_173712-individual_power`. Its recorded recovery workload is
128 KiB/QD128 sequential write for 300 seconds. The generating main script is
absent from both the standalone archive and its report attachment. The other
SIT `Nvme_Power_on_off_Stress.py` is an independent-power functional test using
1 MiB/QD32 and a fixed 16 GT/s check; it is not a complete R123 implementation.
