# CTC JEDEC 219 FIO workloads

The single-device tool launches the selected JEDEC-profile workload. The parallel wrapper starts the same profile across its configured test drives. Write workloads act on the selected media.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctc_jdec219_fio.sh](ctc_jdec219_fio.sh) | Configures and runs the JEDEC 219 FIO profile (`#!/bin/bash` on line 1). | `bash ctc_jdec219_fio.sh -h` shows flags: `-j` (enable stress), `-d <nvme_device_name>`, `-t <fio_runtime>`. |
| [run_jdec219_parrallel.sh](run_jdec219_parrallel.sh) | Runs `./ctc_jdec219_fio.sh -j` in parallel across discovered `nvme[0-9]+n1` drives (`#!/bin/bash` on line 1). | Keep the single-device script beside it and run `sudo bash run_jdec219_parrallel.sh <runtime>` (e.g., `7200s`, `2h`, `2d`). |
