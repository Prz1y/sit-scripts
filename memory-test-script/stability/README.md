# Memory state across reboot

This Linux case runs memtester across reboots and records memory, SEL and kernel logs. The checked-in loop condition runs three test cycles.

## How to use

Prepare memtester, bc and ipmitool on the assigned SUT and run from a dedicated test directory. Use an executable copy of the script because the resume hook placed in `/root/.bash_profile` calls it directly.

```bash
chmod +x mem_reboot_v4.sh
sudo bash mem_reboot_v4.sh
```

The first start clears SEL, dmesg and `/var/log/messages`, then reboots. The configured root login resumes the run. Preserve the pre-test logs and use the case's authorized reboot window. The working directory contains `count`, `envlog` and the runtime logs. The completed evidence goes into `mem_reboot_<timestamp>/`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [mem_reboot_v4.sh](mem_reboot_v4.sh) | Maintains the case cycle counter, runs memory stress and records state across restarts. | Start from the assigned SUT's dedicated test directory and use the root login sequence to resume after each reboot. |
