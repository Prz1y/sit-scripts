# Mellanox IRQ tools

Supply an Ethernet interface or InfiniBand device. The display form is read-only. The set form changes IRQ affinity.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [show_irq_affinity.sh](show_irq_affinity.sh) | Reports IRQ CPU affinity for the selected interface or IB device. | `bash show_irq_affinity.sh <interface-or-IB-device> [show_cpu_number]`. |
| [set_irq_affinity_cpulist.sh](set_irq_affinity_cpulist.sh) | Applies a selected CPU list to the device IRQs. | `sudo bash set_irq_affinity_cpulist.sh <cpu-list> <interface-or-IB-device>`. |
| [common_irq_affinity.sh](common_irq_affinity.sh) | Shared IRQ discovery and format functions. | Sourced by the display and set scripts. Keep all three files together. |

## References

- [Original affinity behavior and modes](README.txt)
