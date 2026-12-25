# ezFIO cross-platform device tests

Run the Linux Python or Windows PowerShell edition with FIO installed and an explicitly selected test drive. Preconditioning and writes can overwrite the selected drive.

## How to use

Keep the included ODS template with the runner when generating spreadsheets. Use the included user guide for workload modes and result interpretation. The namespace operations in the overprovisioning notes change the device layout.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ezfio.py](ezfio.py) | Runs the Linux FIO suite against a block device. | `sudo python3 ezfio.py -d <test-device>`. Optional `-u` selects utilization and `-o` selects the output destination. |
| [ezfio.ps1](ezfio.ps1) | Runs the Windows FIO suite against a numbered physical drive. | From elevated Windows PowerShell use `.\ezfio.ps1 -drive <disk-number>`. `-help` displays usage and drive information. |
| [ezfio.bat](ezfio.bat) | Batch entry for the Windows workflow. | Open the batch file to confirm its bundled PowerShell invocation and arguments. Keep it next to `ezfio.ps1`. |
| [combine.py](combine.py) | Appends an ezFIO ODS result sheet to an existing workbook (Python 3 UTF-8 ODS XML/zip merge). | `python3 combine.py --source <old.ods> --append <new.ods> --suffix <_label> --color <rrggbb> --output <combined.ods>`. All five options are required. |

## References

- [Base ODS template](original.ods)
- [ezFIO user guide](ezFIO%20User%20Guide.pdf)
- [NVMe namespace and overprovisioning reference](change%20op.txt)
