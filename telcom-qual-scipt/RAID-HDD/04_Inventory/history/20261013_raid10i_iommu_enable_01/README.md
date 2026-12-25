# 20261013 raid10i iommu enable 01

Archived case material for RAID and PCIe inventory. Host/drive identification, PCIe/IOMMU topology, reachable controller state and supporting evidence.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [02199ddbc2_preflight_connect.sh](02199ddbc2_preflight_connect.sh) | Recorded preflight connect helper for IOMMU and PCIe mapping. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [0b899250a2_detail_connect.sh](0b899250a2_detail_connect.sh) | Recorded detail connect helper for IOMMU and PCIe mapping. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [20a9b52ee0_verify_connect.sh](20a9b52ee0_verify_connect.sh) | Checks or captures evidence for IOMMU and PCIe mapping. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [24f1fba185_inspect_workbook.py](24f1fba185_inspect_workbook.py) | Reads or verifies the workbook evidence for IOMMU and PCIe mapping. | Use Python with the saved case workbook and paths specified by the archived helper. |
| [296a98d4ba_configure_iommu.sh](296a98d4ba_configure_iommu.sh) | Carries out the recorded preparation or transition for IOMMU and PCIe mapping. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [5b333b3581_configure_connect.sh](5b333b3581_configure_connect.sh) | Carries out the recorded preparation or transition for IOMMU and PCIe mapping. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [a4ac1f4402_preflight_detail.sh](a4ac1f4402_preflight_detail.sh) | Recorded preflight detail helper for IOMMU and PCIe mapping. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [add3d47024_verify_iommu_ro.sh](add3d47024_verify_iommu_ro.sh) | Checks or captures evidence for IOMMU and PCIe mapping. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [cee72be1cb_preflight_ro.sh](cee72be1cb_preflight_ro.sh) | Recorded preflight ro helper for IOMMU and PCIe mapping. | Inspect its arguments, paths and companion files in the original case before using the case shell. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
