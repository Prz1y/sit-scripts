# 20261022 定位12盘机器

Archived case material for RAID and PCIe inventory. Host/drive identification, PCIe/IOMMU topology, reachable controller state and supporting evidence.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [3cf0ab36cd_parse_raid_probe.py](3cf0ab36cd_parse_raid_probe.py) | Analyzes recorded output for drive and virtual-drive layout. | Use Python with the original raw artifact or log directory as identified in the file. |
| [873e207a24_parse_host85_probe.py](873e207a24_parse_host85_probe.py) | Analyzes recorded output for this case. | Use Python with the original raw artifact or log directory as identified in the file. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
