# SUT power sampling and load

Run on the assigned Linux SUT with FIO, SPECPower and BMC access. The configured FIO workload can write to the selected NVMe devices.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_power_test.sh](run_power_test.sh) | Starts FIO, the device sampler and SPECPower in order. | Review the SUT paths and `fio_nvme_power.fio` targets, then `sudo bash run_power_test.sh`. |
| [stop_power_test.sh](stop_power_test.sh) | Stops the processes used by the power measurement workflow. | Run `sudo bash stop_power_test.sh` for the matching case before copying the results. |
| [bmc_sampler.py](bmc_sampler.py) | Streams BMC and NVMe telemetry into CSV files. | The launcher starts it automatically. For standalone collection configure the SUT and run `python3 bmc_sampler.py`. |
| [fio_nvme_power.fio](fio_nvme_power.fio) | Defines raw-device load for power measurement. | The SUT launcher passes this to FIO. Set targets and verify the selected job profile before the run. |
