# NVMe Long-Duration Stress Test

Keep `nvme_stress_test.sh` and `summarize_latency.py` in the same directory.
Run as root with Bash, fio, nvme-cli, Python 3, gnuplot, sysstat (`mpstat`),
pciutils (`lspci`), and ipmitool. fio must support JSON output and nanosecond
latency logs, as in fio 3.29.

Both `start` and `dryrun` write to the selected namespaces. `start` first performs
security erase with `nvme format -s 1`. Device arguments omit the `/dev/` prefix.

## Usage

Set the expected negotiated PCIe speed and width for the target product.
Defaults are 32 GT/s and x4.

```bash
NVME_EXPECTED_SPEED=32 NVME_EXPECTED_WIDTH=4 \
  bash nvme_stress_test.sh start SSD_MODEL nvme0n1 nvme1n1 nvme2n1 nvme3n1

bash nvme_stress_test.sh status
bash nvme_stress_test.sh stop nvme0n1
```

`start` launches one nohup background worker per namespace. `SSD_MODEL` labels
the result directory. Keep device identity and occupancy checks in the calling
workflow before launching the test.

For a short sequence using 16 GiB sequential and 1 GiB random regions,
2-second stress phases, and no ramp or inter-stage pause:

```bash
NVME_DRYRUN_SEQ_SIZE=16G NVME_DRYRUN_RAND_SIZE=1G \
NVME_DRYRUN_RUNTIME=2 NVME_DRYRUN_RAMP=0 NVME_STEP_PAUSE=0 \
  bash nvme_stress_test.sh dryrun SSD_MODEL nvme0n1
```

`dryrun` skips security erase. Defaults are 10 GiB regions, 60-second stress
phases, 60-second ramps, and 30-second inter-stage pauses. `NVME_DRYRUN_*`
variables affect only dryrun; `NVME_STEP_PAUSE` controls inter-stage pauses.

## Test sequence

| Stage | Block size | Jobs | Queue depth | Duration or loops |
|---|---|---:|---:|---|
| Sequential-write preconditioning | 128K | 1 | 128 | Full device, 2 loops |
| Sequential read | 128K | 1 | 128 | 2 hours |
| Sequential write | 128K | 1 | 128 | 10 hours |
| Random-write preconditioning | 4K | 4 | 128 | Full device, 2 loops |
| Random read | 4K | 8 | 128 | 2 hours |
| Random write | 4K | 8 | 128 | 10 hours |
| Random mixed I/O, 70% read / 30% write | 4K | 8 | 128 | 2 hours |

Timed phases total 26 hours, plus preconditioning, ramps, collection, and
inter-stage pauses. Multiple namespaces run in parallel.

## Collection and output

Results are saved under `nvme_stress_result_<product>/<namespace>_<timestamp>/`
beside the script. Each result directory contains `main.log`, device/SMART
snapshots, per-stage outputs, and final OS/BMC logs.

- Bandwidth, IOPS, latency, and CPU utilization are sampled every second.
  Temperature is sampled every 10 seconds. Negotiated PCIe speed and width are
  checked against the configured values every 600 seconds.
- Each stage generates bandwidth, IOPS, total-latency, and temperature SVG
  curves. fio CSV uses comma separators; latency is converted from nanoseconds
  to microseconds. Plots include all jobs and both I/O directions where present.
- `fio_output.log` contains fio JSON. `latency_summary.csv` extracts minimum,
  mean, and maximum total latency in microseconds for each reported direction.
- Complete stage dmesg and BMC SEL logs are retained alongside keyword extracts.
  `99_messages.log` is collected from `/var/log/messages`, falling back to
  `/var/log/syslog`, then `journalctl --no-pager`.
- A failed erase stops the worker before I/O. Link mismatches and curve/latency
  collection failures propagate to the worker state.

Workers write `.nvme_stress_test_<namespace>.state`; `ALL_DONE` identifies
completion. The main log and stage files contain the associated outputs.

The script clears dmesg at startup. When starting several workers, save and
clear the baseline once, then launch with `NVME_DMESG_PRECLEARED=1` to share
the same log window.
