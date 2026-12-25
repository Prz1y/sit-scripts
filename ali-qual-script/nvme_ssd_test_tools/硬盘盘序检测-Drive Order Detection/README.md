# NVMe drive order and bay detection

These Linux scripts enumerate candidates by PCI BDF. The full-population script writes and verifies a marker on each selected test drive. The interactive script uses read activity and records the observed bay.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [disk_order_verify.sh](disk_order_verify.sh) | Verifies full-population recognition and sequential read/write evidence. | Set the expected disk count and test selection, then `sudo bash disk_order_verify.sh` on the test host. |
| [disk_order_verify_interactive.sh](disk_order_verify_interactive.sh) | Maps an active drive to the bay seen by the operator. | Run `sudo bash disk_order_verify_interactive.sh` in an interactive terminal and use its prompts to record the observed bays. |
