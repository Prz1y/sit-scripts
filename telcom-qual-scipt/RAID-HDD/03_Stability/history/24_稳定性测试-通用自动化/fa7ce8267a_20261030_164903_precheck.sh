#!/bin/bash
set -u
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== TARGET IDENTITY ==\n'
hostname -f 2>&1 || hostname
cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name /sys/class/dmi/id/product_serial 2>&1
printf '\n== OS / BOOT ==\n'
cat /etc/os-release | head -8
uname -a
uptime -s
cat /proc/sys/kernel/random/boot_id
printf '\n== OCCUPANCY ==\n'
ps -eo pid,ppid,etime,stat,cmd --sort=start_time | grep -E '[f]io|[c]tyun_cycle_launch|[c]ycle_test|[d]isk_stress|[h]dd_stress|[r]eboot.*loop' || true
pgrep -a -x fio || true
tmux ls 2>&1 || true
printf '\n== DISKS / ROOT DEVICE ==\n'
findmnt -no SOURCE,FSTYPE,TARGET /
lsblk -d -b -o NAME,TYPE,SIZE,MODEL,SERIAL,ROTA
lsblk -o NAME,TYPE,PKNAME,SIZE,FSTYPE,MOUNTPOINTS
printf '\n== SCSI / RAID CARD ==\n'
lsscsi -g 2>&1 || true
lspci -Dnnk | grep -A4 -Ei 'RAID|SAS|SCSI' || true
command -v ps3cli || true
ps3cli /c1 /e65 /sall show 2>&1
ps3cli /c1 /vall show all 2>&1
printf '\n== EXISTING OUTPUT DIRS ==\n'
ls -la /home/root 2>&1 | head -80
printf '\n== RECENT SEL ==\n'
ipmitool sel elist 2>&1 | tail -30
printf '\n== RECENT KERNEL ERRORS ==\n'
journalctl -k -b -p err..alert --no-pager 2>&1 | tail -40