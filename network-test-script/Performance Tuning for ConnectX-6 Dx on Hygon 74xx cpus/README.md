# ConnectX-6 Dx tuning on Hygon 74xx

Paired server/client tuning applies IP and IRQ/NUMA placement before measuring throughput. Use the version and settings from the tuning notes for the assigned ports.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [A_run.sh](A_run.sh) | Configures peer-side NIC and IRQ placement and starts iperf servers. | Review the configured interfaces and addressing, then `sudo bash A_run.sh` on the assigned peer. |
| [B_run.sh](B_run.sh) | Configures the local client and starts the throughput cases. | After the peer is ready use `sudo bash B_run.sh` on the matching client with the assigned configuration. |

## Subdirectories

- [Earlier CX6 Dx tuning attempts](Deprecated%20scripts/README.md)

## References

- [Original scope and tuning observations](test-notes.txt)
