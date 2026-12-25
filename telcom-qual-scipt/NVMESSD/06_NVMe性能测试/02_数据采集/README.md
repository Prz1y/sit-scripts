# NVMe FIO JSON collection

Aggregates completed FIO JSON and generates case CSV and XLSX views. Use the selected single-drive and multi-drive test evidence from the same run.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [collect.py](collect.py) | Reads raw FIO JSON and builds CSV summaries and the performance XLSX report. | `python3 collect.py <result-dir> [single-device] [comma-separated-multi-devices] [mixed-numjobs] [mixed-qd]` (`mixed-numjobs` defaults to `4`, `mixed-qd` defaults to `64`). |

## Dependencies

- Python 3 and workbook writer dependency (`openpyxl`) used when generating `.xlsx` output.
