# Kdump crash and recovery qualification

Runs in-band and out-of-band crash collection, checks recovery, and records dump and SOL evidence. It deliberately causes a crash and reboot on the selected SUT.

## Working directory and dependencies

- Run from `ali-qual-script/kdump_auto_test/` (or pass the script path) on the Linux controller with Python 3 (stdlib only).
- Controller dependencies: `sshpass`, `ipmitool`.
- SUT dependencies: `kdump` / `kexec-tools` (RHEL/CentOS/CTYOS) or `kdump-tools` (Debian/Ubuntu), plus BMC SOL support.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [kdump_auto_test.py](kdump_auto_test.py) | Orchestrates kdump setup, crash triggering, recovery wait, and vmcore verification over SSH and IPMI. | `python3 kdump_auto_test.py --help` on the controller. Required: `--sut-ip`, `--bmc-ip`, `--bmc-user`, `--bmc-pass`, `--ssh-user`, `--ssh-pass`. |

## Options and defaults

| Option | Default | Description |
| --- | --- | --- |
| `--ssh-port` | `22` | Target SSH port. |
| `--crashkernel-size` | `512M` | `crashkernel=` kernel parameter value. |
| `--crash-method` | `both` | Trigger mode: `inband`, `outband`, or `both`. |
| `--reboot-timeout` | `1200` | Seconds to wait for SSH recovery after reboot. |
| `--crash-timeout` | `1800` | Seconds to wait for crash dump completion. |
| `--sol-log` | `./sol_output.log` | Output path for captured BMC SOL output. |
| `--skip-config` | off | Skip setup steps 1-4 and run crash trigger + verification only. |

## Outputs and test-system changes

- Logging (`kdump_test.log` in the current working directory) is initialized inside `main()` after `parse_args()` via `configure_logging()`, so `--help` exits `0` without creating any files.
- Full runs write `kdump_test.log` and the `--sol-log` file (default `./sol_output.log`).
- On the SUT, setup steps enable/start `kdump`, update `/etc/sysctl.conf` (backup at `/etc/sysctl.conf.kdump_bak`) with NMI panic settings, update `/etc/default/grub` (and `/usr/share/alinux-base-setup/cmdline` if present) with `crashkernel=`, regenerate GRUB config, reboot, and trigger kernel crashes (`echo c > /proc/sysrq-trigger` for `inband`, `ipmitool chassis power diag` for `outband`).
- Check `/var/crash/` for `vmcore` after recovery. Use placeholders such as `<sut-ip>` and `<bmc-ip>` when recording examples.
