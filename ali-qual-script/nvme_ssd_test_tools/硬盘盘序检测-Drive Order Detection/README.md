# NVMe drive order and bay detection

These Linux scripts enumerate NVMe data disks in PCI BDF order. The full-population script writes and verifies a random marker with `dd` (`O_DIRECT` + `fsync`) and SHA-256 readback. The interactive script drives continuous `dd` read activity per disk so an operator can identify the blinking bay. Both scripts use LF line endings.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [disk_order_verify.sh](disk_order_verify.sh) | Verifies full-population recognition and sequential raw read/write evidence. | `sudo bash disk_order_verify.sh` on the test host (aborts if `fio`, `spdk`, `vdbench`, or `iozone` is running). |
| [disk_order_verify_interactive.sh](disk_order_verify_interactive.sh) | Maps active NVMe devices to physical bays observed by an operator. | `sudo bash disk_order_verify_interactive.sh` in an interactive terminal (`y` = next disk, `q` = quit). |

## Environment variables and defaults

| Variable | Default | Applies to | Description |
| --- | --- | --- | --- |
| `EXPECT_COUNT` | `12` | Both | Expected NVMe data-disk count. |
| `ALLOW_PARTIAL` | `0` | Both | Set `1` to proceed when detected count differs from `EXPECT_COUNT`. |
| `BLOCKS_1M` | `4096` | Both | Pattern size in MiB (4 GiB default); used when `VERIFY=1` in interactive mode. |
| `FULL_READ` | `0` | `disk_order_verify.sh` | Set `1` for an extra full-disk read pass per disk. |
| `VERIFY` | `0` | `disk_order_verify_interactive.sh` | Set `1` to also run the write+readback SHA-256 check per disk. |
| `READ_GB` | `64` | `disk_order_verify_interactive.sh` | Read size (GiB) per looping `dd` pass. |

## Outputs and test-system changes

- `disk_order_verify.sh` writes `/root/disk_order_verify_<timestamp>/{summary.txt,mapping.csv,per_disk/}`.
- `disk_order_verify_interactive.sh` writes `/root/disk_order_interactive_<timestamp>/{summary.txt,mapping.csv,per_disk/}`.
- **Destructive write warning**: `disk_order_verify.sh` (and `disk_order_verify_interactive.sh` when `VERIFY=1`) overwrites the first `BLOCKS_1M` MiB of each unmounted non-OS NVMe data device. Mounted disks, RAID/dm members, and non-NVMe disks are skipped.
