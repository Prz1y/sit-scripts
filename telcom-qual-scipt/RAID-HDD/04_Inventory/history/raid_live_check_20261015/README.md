# raid live check 20261015

Archived case material for RAID and PCIe inventory. Host/drive identification, PCIe/IOMMU topology, reachable controller state and supporting evidence.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [23ea4371b1_details.sh](23ea4371b1_details.sh) | Recorded details helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [7621c19dbd_pass_update.py](7621c19dbd_pass_update.py) | Builds or updates workbook records for drive and virtual-drive layout. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [9fc33b0e42_download.py](9fc33b0e42_download.py) | Transfers or preserves the captured evidence for drive and virtual-drive layout. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [a8369cf264_process.sh](a8369cf264_process.sh) | Recorded process helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [a9bdabb6de_final_check.sh](a9bdabb6de_final_check.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a9d82d2319_build.mjs](a9d82d2319_build.mjs) | Builds or updates workbook records for drive and virtual-drive layout. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [c7d947fefb_query.py](c7d947fefb_query.py) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [d3923ab230_verify.sh](d3923ab230_verify.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [d8b5d5cabc_combine.mjs](d8b5d5cabc_combine.mjs) | Builds or updates workbook records for drive and virtual-drive layout. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [ea233a8212_classify.py](ea233a8212_classify.py) | Analyzes recorded output for drive and virtual-drive layout. | Use Python with the original raw artifact or log directory as identified in the file. |
| [f4f998e228_finalize.py](f4f998e228_finalize.py) | Builds or updates workbook records for drive and virtual-drive layout. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
