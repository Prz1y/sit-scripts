# 20261103 ssd fio

Archived case material for RAID/HDD and SATA SSD performance. FIO preparation, run control, workload settings and result analysis.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [4c6aac7896_verify_real_fio.py](4c6aac7896_verify_real_fio.py) | Reads or verifies the workbook evidence for FIO and workload measurements. | Use Python with the saved case workbook and paths specified by the archived helper. |
| [795562cd78_smoke_functions.sh](795562cd78_smoke_functions.sh) | Executes or controls the archived workflow for FIO and workload measurements. | Use as the corresponding case stage with its original workload settings and companion files. |
| [dc37abdbf7_definitions.sh](dc37abdbf7_definitions.sh) | Builds or updates workbook records for FIO and workload measurements. | Use the case shell from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [ea780edba4_failure_injection.sh](ea780edba4_failure_injection.sh) | Carries out the recorded preparation or transition for FIO and workload measurements. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
