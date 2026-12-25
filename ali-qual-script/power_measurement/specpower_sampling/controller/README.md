# Controller-side meter and report

Run the Windows launchers on the meter/controller laptop. The pull script runs from a Linux/WSL environment with access to the configured SUT.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_ptd_power.bat](run_ptd_power.bat) | Starts the PTDaemon-side meter capture. | Set the local PTDaemon installation and instrument connection, then run from the controller command prompt. |
| [run_laptop_sampler.bat](run_laptop_sampler.bat) | Starts the laptop instrument sampler from Windows. | Keep it beside `laptop_sampler.py` and use a Python environment with its instrument dependencies. |
| [laptop_sampler.py](laptop_sampler.py) | Samples external instrument readings on the laptop. | `python laptop_sampler.py --once` checks a single sample. `--interval <seconds>` controls continuous polling. |
| [pull_results.sh](pull_results.sh) | Retrieves SUT BMC/NVMe CSVs and SPECPower artifacts. | Configure the authorized SUT and local destination, then `bash pull_results.sh` from WSL or Linux. |
| [fill_template.py](fill_template.py) | Fills an energy-test workbook with the combined observations. | Supply `--template`, `--director`, `--bmc` and `--laptop` with their recorded files. `--nvme`, `--ptd` and `--out` identify optional inputs and output. |
