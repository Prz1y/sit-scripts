# NIC inventory and IRQ affinity

Inventory provides PCI BDF, NUMA locality and address mapping. The IRQ helpers show and set the IRQ CPU lists where supported.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic-info.sh](nic-info.sh) | Lists NIC PCI IDs, locality and IP addressing. | `bash nic-info.sh` on the Linux test host. Use the mapping to choose interfaces for the case. |

## Subdirectories

- [Mellanox IRQ tools](irq_affinity/README.md)
