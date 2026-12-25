# redfish10i 20261010

Archived case material for RAID BMC and Redfish. BMC view, SEL/Redfish samples and case evidence for the selected RAID device.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [236c8dc493_run_collection.py](236c8dc493_run_collection.py) | Checks or captures evidence for BMC, SEL or Redfish. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4b1ef2e868_finalize_evidence.py](4b1ef2e868_finalize_evidence.py) | Finalizes evidence or result metadata for case evidence. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [9812b8fce4_collect_raid_redfish.py](9812b8fce4_collect_raid_redfish.py) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [c64a712b48_probe.py](c64a712b48_probe.py) | Checks or captures evidence for BMC, SEL or Redfish. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
