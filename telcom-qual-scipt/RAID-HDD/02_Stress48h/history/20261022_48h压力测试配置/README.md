# 20261022 48h压力测试配置

Archived case material for RAID 48-hour pressure. Long-duration FIO preparation, readiness checks, telemetry and completion analysis.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [04d70268dd_status_48h.sh](04d70268dd_status_48h.sh) | Checks or captures evidence for FIO and workload measurements. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [0f42ae11af_remote176_stress.py](0f42ae11af_remote176_stress.py) | Executes or controls the archived workflow for FIO and workload measurements. | Use the original controller and selected test host with the archived worker/configuration. |
| [298c072de2_restart_watch.sh](298c072de2_restart_watch.sh) | Checks or captures evidence for FIO and workload measurements. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [34e271eeea_pd_counters.sh](34e271eeea_pd_counters.sh) | Analyzes recorded output for FIO and workload measurements. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [425a6ffc70_check_stress_start.sh](425a6ffc70_check_stress_start.sh) | Checks or captures evidence for FIO and workload measurements. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4db4a511ed_collect.py](4db4a511ed_collect.py) | Builds or updates workbook records for FIO and workload measurements. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [57c29f9e11_count_points.sh](57c29f9e11_count_points.sh) | Analyzes recorded output for FIO and workload measurements. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [676a14e696_restart_watch_v3.sh](676a14e696_restart_watch_v3.sh) | Checks or captures evidence for FIO and workload measurements. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [85061a2e69_pd_counters2.sh](85061a2e69_pd_counters2.sh) | Analyzes recorded output for FIO and workload measurements. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [8791e6e357_stop_stress_20261023.sh](8791e6e357_stop_stress_20261023.sh) | Executes or controls the archived workflow for FIO and workload measurements. | Use as the corresponding case stage with its original workload settings and companion files. |
| [c1d844adf9_peek2.sh](c1d844adf9_peek2.sh) | Recorded peek2 helper for FIO and workload measurements. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [d3982a61ae_peek_stress.sh](d3982a61ae_peek_stress.sh) | Executes or controls the archived workflow for FIO and workload measurements. | Use as the corresponding case stage with its original workload settings and companion files. |
| [e0bcb50f07_check_vd_bgi.sh](e0bcb50f07_check_vd_bgi.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
