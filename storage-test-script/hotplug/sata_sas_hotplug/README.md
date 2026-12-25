# SATA/SAS physical hotplug

An operator-driven slow insertion/removal test with idle and active-I/O variants. It logs identity, attach state, SMART and OS evidence for the chosen drives.

## How to use

Read the attached guide for the on-site prompts and prerequisites. Use serial numbers to identify drives across re-enumeration. The I/O variant writes to the test devices.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [sata_sas_hotplug_test.sh](sata_sas_hotplug_test.sh) | Runs R048 without I/O or R049 with I/O. | `sudo bash sata_sas_hotplug_test.sh --help` lists options. Use `--case R048 --sns <serial-list>` or `--case R049 --sns <serial-list>` for the corresponding assigned case. |

## References

- [Original test and deployment guide](%E4%BD%BF%E7%94%A8%E8%AF%B4%E6%98%8E.md)
