# Tianyi Cloud NVMe hotplug

Unified eight-case NVMe hotplug package with kernel/user-space paths and manual or slot-power operation. Keep the companion shell file beside the main launcher.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_hotplug_unified_v2.sh](nvme_hotplug_unified_v2.sh) | Main launcher for the case matrix and evidence collection. | `bash nvme_hotplug_unified_v2.sh --help` shows the mode, drive identifiers and case options. Use the full guide to match the requested variant and prepare the test data. |
| [nvme_hotplug_userspace.sh](nvme_hotplug_userspace.sh) | Implements the SPDK/userspace flows for workbook rows 65 and 66. | Sourced by the launcher. The helper binds only the explicitly selected BDFs and uses the matching SPDK/FIO tools. |

## References

- [Full procedure, target options and evidence](%E4%BD%BF%E7%94%A8%E6%89%8B%E5%86%8C.md)
- [Workbook case coverage](hotplug_case_coverage.md)
