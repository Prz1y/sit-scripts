# R053 firmware transitions without I/O

The script alternates the case's two NVMe firmware revisions and checks activation. It expects the case firmware images in its configured firmware directory.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_fw_upgrade_downgrade_no_io.sh](nvme_fw_upgrade_downgrade_no_io.sh) | Runs R053 firmware up/down with no I/O workload. | Verify the SHA-256 of the two assigned images and the target SSDs. `bash nvme_fw_upgrade_downgrade_no_io.sh --dryrun` previews the configured case. |
