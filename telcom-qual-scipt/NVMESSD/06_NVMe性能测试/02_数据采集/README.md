# NVMe FIO JSON collection

Aggregates completed FIO JSON and generates case CSV and XLSX views. Use the selected single-drive and multi-drive test evidence from the same run.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [collect.py](collect.py) | Reads raw FIO JSON and builds the performance report. | `python3 collect.py <result-dir> [single-device] [comma-separated-multi-devices] [mixed-numjobs]` with the workbook dependency available. |
