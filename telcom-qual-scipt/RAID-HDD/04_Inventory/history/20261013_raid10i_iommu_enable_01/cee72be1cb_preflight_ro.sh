#!/bin/bash
set -u
export LC_ALL=C
printf '[Time]\n'
date --iso-8601=seconds
printf '[User processes]\n'
ps -eo pid,ppid,comm | awk 'NR==1 || $2!=2'
printf '[Tmux sessions]\n'
tmux list-sessions 2>&1 || true
printf '[Current boot]\n'
cat /proc/sys/kernel/random/boot_id
cat /proc/cmdline
printf '[GRUB tools and paths]\n'
command -v grubby grub2-mkconfig
ls -l /etc/grub2.cfg /etc/grub2-efi.cfg 2>&1
if [ -d /sys/firmware/efi ]; then printf 'BOOT_MODE=UEFI\n'; else printf 'BOOT_MODE=BIOS\n'; fi
find /boot/efi/EFI -maxdepth 3 -name grub.cfg -print
printf '[Default kernel]\n'
grubby --default-kernel
grubby --info=DEFAULT
printf '[Boot storage]\n'
df -h /boot /boot/efi
