# NIC inventory and IRQ affinity

Inventory prints PCI BDF, NUMA node, and first IPv4 address for each physical network interface. The IRQ helpers inspect and set IRQ CPU lists where supported.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic-info.sh](nic-info.sh) | Read-only listing of physical NICs under `/sys/class/net` (excluding `lo`, requiring a `device` symlink). | `bash nic-info.sh` on the Linux test host. Prints `<iface>: BDF=<bdf>, NUMA=<numa>, IP=<ipv4>` to stdout using `ip -4 addr show` and PCRE `grep -oP`. |

## Subdirectories

- [Mellanox IRQ tools](irq_affinity/README.md)
