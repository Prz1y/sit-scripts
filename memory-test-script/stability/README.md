# Memory state across reboot

This Linux case runs `memtester` across reboots and records memory, SEL and kernel logs. The checked-in loop condition runs three test cycles (`count -le 3`).

## How to use

Prepare `memtester`, `bc` and `ipmitool` on the assigned SUT and run from a dedicated test directory. Use an executable copy of the script because the resume hook placed in `/root/.bash_profile` calls `./mem_reboot_v4.sh` directly.

```bash
chmod +x mem_reboot_v4.sh
sudo bash mem_reboot_v4.sh
```

## Runtime behavior and outputs

- First start appends `cd <pwd>` and `./mem_reboot_v4.sh` to `/root/.bash_profile`, runs `ipmitool sel clear`, clears `dmesg -c`, truncates `/var/log/messages` (or `/var/log/syslog` if present), writes `envlog`, removes `count`, and calls `init 6`. Preserve pre-test logs and use an authorized reboot window.
- Each cycle runs `memtester <memsize>G` where `<memsize>` is `int(MemTotal * 0.9 / 1024 / 1024)` computed via `bc`, bounded by `timeout 5m` (`timeout 30m` every 50th cycle, unreachable with the default `count -le 3`). It records `free -h` into `mem_reboot.log`, sleeps 20s, calls `sync`, and reboots. (`EnvSetting()` is defined in the script but commented out.)
- On completion it removes the last two lines from `/root/.bash_profile` (via `tac | sed '1,2d' | tac`), collects `ipmitool sel elist`, `dmesg`, and system logs (`/var/log/messages`, else `/var/log/syslog`, else `journalctl --no-pager`) into `mem_reboot_<YYYYmmddHHMMSS>/` alongside `count`, `envlog`, `mem_reboot.log`, and `memtest.log`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [mem_reboot_v4.sh](mem_reboot_v4.sh) | Maintains the case cycle counter, runs memory stress and records state across restarts. | Start from the assigned SUT's dedicated test directory and use the root login sequence to resume after each reboot. |
