# SUT power sampling and load

Run on the assigned Linux SUT with `tmux`, `fio`, `ipmitool`, `python3`, and SPECpower installed at `/home/SPECpower2008-1.10`. The FIO workload performs raw sequential writes to the selected NVMe devices.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_power_test.sh](run_power_test.sh) | Launches 3 detached `tmux` sessions under `/home/SPECpower2008-1.10/test59`: `pwrfio` (`fio fio_nvme_power.fio`, expects `>=12` processes), `pwrmon` (`python3 bmc_sampler.py`), and `pwrspec` (`./runspecpower.sh`). | Verify target drives in `fio_nvme_power.fio`, then `sudo bash run_power_test.sh`. Aborts if `fio` or `org.spec.power` is already running. |
| [stop_power_test.sh](stop_power_test.sh) | Kills `pwrfio`/`pwrmon`/`pwrspec` tmux sessions and terminates `org.spec.power`, `fio`, `ptd-linux-x86`, and `bmc_sampler`. | Run `sudo bash stop_power_test.sh` before collecting results. |
| [bmc_sampler.py](bmc_sampler.py) | Samples DCMI/PSU/CPU/MEM/FAN sensors every 3 s and NVMe composite temperatures every 10th cycle (~30 s). | Writes `/home/SPECpower2008-1.10/test59/logs/bmc_*.csv` and `nvme_temps_*.csv`. Use `ONCE=1 python3 bmc_sampler.py` for a single-cycle smoke check. |
| [fio_nvme_power.fio](fio_nvme_power.fio) | 12-drive raw write job (`libaio`, `direct=1`, `rw=write`, `bs=128k`, `iodepth=128`, `numjobs=1`, `time_based=1`, `runtime=28800`, `size=100G`). | Targets `/dev/nvme0n1` through `/dev/nvme11n1`; update filenames to match the authorized SUT drives. |

## Outputs and test-system changes

- Console logs and telemetry CSVs are written under `/home/SPECpower2008-1.10/test59/logs/`.
- **Destructive write warning**: `fio_nvme_power.fio` overwrites the first 100 GiB of each listed `/dev/nvme*n1` device.
