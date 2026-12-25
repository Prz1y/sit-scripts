# Mellanox IRQ tools

Inspect or bind IRQ CPU affinity for an Ethernet interface or InfiniBand device. The display script is read-only; the set script writes `/proc/irq/<irq>/smp_affinity`.

## Working directory and dependencies

Run from this directory (`network-test-script/diagnostics/irq_affinity/`), because both entry scripts call `source common_irq_affinity.sh` with a relative path.

- Linux with Bash, `ethtool`, `grep` (`-P`), `sed`, and access to `/proc/interrupts`, `/proc/irq/`, and `/sys/class/`.
- Root privileges (`sudo`) are required to modify `/proc/irq/<irq>/smp_affinity`.

## Commands

```bash
# Read-only: print hex smp_affinity mask for each IRQ (add literal show_cpu_number to include cpu list)
bash show_irq_affinity.sh <interface-or-IB-device> [show_cpu_number]

# Modifying: round-robin discovered IRQs across the specified CPU list
sudo bash set_irq_affinity_cpulist.sh <cpu-list> <interface-or-IB-device>
```

`<cpu-list>` accepts comma-separated core numbers (`0,1,2,3`) or ranges (`0-3`). Note: in the current `set_irq_affinity_cpulist.sh`, mixing single core numbers and hyphenated ranges drops the standalone single cores when `CPULIST` is rebuilt from range tokens only; pass either all single cores or all ranges.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [show_irq_affinity.sh](show_irq_affinity.sh) | Reports IRQ `smp_affinity` masks (and optional CPU list) for a NIC or IB device. | `bash show_irq_affinity.sh <interface-or-IB-device> [show_cpu_number]`. |
| [set_irq_affinity_cpulist.sh](set_irq_affinity_cpulist.sh) | Assigns discovered device IRQs to the requested CPU list. | `sudo bash set_irq_affinity_cpulist.sh <cpu-list> <interface-or-IB-device>`. |
| [common_irq_affinity.sh](common_irq_affinity.sh) | Shared IRQ discovery, mask formatting, display, and write helpers. | Sourced by both scripts; keep all three files in the same directory. |

## References

- [Original affinity behavior and modes](README.txt)
