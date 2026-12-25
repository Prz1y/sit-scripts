# CTC JEDEC 219 FIO workloads

The single-device tool launches the selected JEDEC-profile workload. The parallel wrapper starts the same profile across its configured test drives. Write workloads act on the selected media.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctc_jdec219_fio.sh](ctc_jdec219_fio.sh) | Configures and runs the JEDEC 219 FIO profile. | `bash ctc_jdec219_fio.sh -h` shows the device and workload arguments. |
| [run_jdec219_parrallel.sh](run_jdec219_parrallel.sh) | Runs the configured set of drives in parallel for the requested duration. | Review its device list, keep the single-device script beside it and run `sudo bash run_jdec219_parrallel.sh <runtime>`. |
