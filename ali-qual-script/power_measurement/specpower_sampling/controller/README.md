# Controller-side meter and report

Run the Windows launchers on the meter/controller laptop. The pull script runs from a Linux/WSL environment with access to the configured SUT.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_ptd_power.bat](run_ptd_power.bat) | Starts PTDaemon on the laptop (`ptd-windows-x86.exe -p 8888 -l ..\logs\ptd_power.csv 49 COM6` from `ptd_win\`). | Configure the local PTDaemon binary, meter ID, and serial port (default `COM6`), then run from Windows Command Prompt. |
| [run_laptop_sampler.bat](run_laptop_sampler.bat) | Windows wrapper running `python laptop_sampler.py`. | Keep it beside `laptop_sampler.py` with `pyserial` installed. |
| [laptop_sampler.py](laptop_sampler.py) | Polls Yokogawa WT310E (`COM6`, 9600 8N1) and PCsensor TEMPerX232 (`COM8`, 9600 8N1) into `logs/laptop_*.csv`. | `python laptop_sampler.py [--once] [--interval 3.0]`. |
| [pull_results.sh](pull_results.sh) | Retrieves SUT `test59/logs/*.csv` and the newest `*.director.log` from `/home/SPECpower2008-1.10`. | Set `SSHPASS` and `TARGET_HOST` (optional `DEST`, default `./specpower_results`), then `bash pull_results.sh` from WSL/Linux (requires `sshpass`). |
| [fill_template.py](fill_template.py) | Fills an energy-test XLSX template (copying it, leaving the original untouched) and prints per-level summary/verdict. | Requires `openpyxl`. Required flags: `--template`, `--director`, `--bmc`, `--laptop`. Optional: `--nvme`, `--ptd`, `--out`, `--sample-secs` (default `600`), `--rating` (default `1300.0`). |

> Note: Check the `scp` quoting on `pull_results.sh:19` before running (`'root@"${TARGET_HOST}":...'` single-quotes `${TARGET_HOST}` and blocks expansion).
