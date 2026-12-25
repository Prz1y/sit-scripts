# 20261013 raid10i identification

Archived case material for RAID and PCIe inventory. Host/drive identification, PCIe/IOMMU topology, reachable controller state and supporting evidence.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [23ef786780_probe_processes.sh](23ef786780_probe_processes.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [2f16f5e602_collect_controller.sh](2f16f5e602_collect_controller.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [32f19afa73_workbook.mjs](32f19afa73_workbook.mjs) | Builds or updates workbook records for drive and virtual-drive layout. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [4aead759e6_remote_readonly.py](4aead759e6_remote_readonly.py) | Executes or controls the archived workflow for drive and virtual-drive layout. | Use the original controller and selected test host with the archived worker/configuration. |
| [4d598c0415_preserve_workbook.py](4d598c0415_preserve_workbook.py) | Builds or updates workbook records for drive and virtual-drive layout. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [8fe5043071_collect_os.sh](8fe5043071_collect_os.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [b7c95a1a61_recheck_os.sh](b7c95a1a61_recheck_os.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
