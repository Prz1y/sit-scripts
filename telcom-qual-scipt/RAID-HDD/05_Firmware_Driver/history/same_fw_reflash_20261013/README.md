# same fw reflash 20261013

Archived case material for RAID firmware and driver. Firmware refresh, driver reload and their before/after verification and capture.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [0a8518aa37_collect_success.py](0a8518aa37_collect_success.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [88c4b6f7f4_retry_ppgawd07_once.sh](88c4b6f7f4_retry_ppgawd07_once.sh) | Recorded retry ppgawd07 once helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [9b268621c2_verify_ppgawd07_retry_ro.sh](9b268621c2_verify_ppgawd07_retry_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [f422aedb88_remote_same_fw.py](f422aedb88_remote_same_fw.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
