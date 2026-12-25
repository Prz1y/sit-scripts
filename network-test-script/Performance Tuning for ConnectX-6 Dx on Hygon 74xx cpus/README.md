# ConnectX-6 Dx tuning on Hygon 74xx

Paired server/client Bash scripts that split `mlx5_comp` IRQs across a NIC NUMA node's CPU halves, assign test `/24` IPv4 addresses, tune route `initcwnd`/`initrwnd=128` and `busy_read`/`busy_poll=100`, open `firewalld` TCP ports `5001-5016` and `6001-6016`, and run dual-port `iperf` bound to the 2nd and 3rd nearest NUMA nodes (skipping the closest sibling die).

## Requirements and system changes

- Linux host pair with root privileges, Bash, `numactl`, `iproute2`, `iperf` (classic v2), and Mellanox `mlx5_core` NICs (`firewall-cmd` used if present).
- Edit `NIC1`/`NIC2` and test subnets at the top of each script to match the live host pair.
- **System changes**: flushes existing addresses on `NIC1`/`NIC2`, overwrites `/proc/irq/<irq>/smp_affinity_list`, changes route `initcwnd`/`initrwnd`, sets `net.core.busy_read=100` and `net.core.busy_poll=100`, adds permanent `firewalld` rules and reloads, and runs `pkill -x iperf`.

## Usage and output

```bash
# On the server peer first (listens on TCP 5001 and 6001, -w 4m -l 1M)
sudo bash A_run.sh

# On the client host (pings peer, prompts y/N and duration [default 60s], runs -P 14 -w 4m -l 1M -N)
sudo bash B_run.sh
```

- `A_run.sh`: runs `iperf` servers in the foreground until interrupted (`Ctrl+C` kills both PIDs).
- `B_run.sh`: writes logs to `/tmp/pair1_result.log` and `/tmp/pair2_result.log` and prints the final `[SUM]` line for each pair.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [A_run.sh](A_run.sh) | Server-side IRQ pinning, IP/route/sysctl/firewall setup, and dual-port `iperf -s`. | Edit `NIC1`/`NIC2` if needed, then `sudo bash A_run.sh` on the peer. |
| [B_run.sh](B_run.sh) | Client-side IRQ pinning, IP/route/sysctl/firewall setup, ping check, and interactive `iperf -c`. | Run `sudo bash B_run.sh` on the client after `A_run.sh` is listening. |

## Subdirectories

- [Earlier CX6 Dx tuning attempts](Deprecated%20scripts/README.md)

## References

- [Original scope and tuning observations](test-notes.txt)
