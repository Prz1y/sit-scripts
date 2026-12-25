#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
dmidecode -s system-serial-number
printf '\nACTIVE_TEST_PROCESSES\n'
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print;found=1} END {exit found ? 20 : 0}'
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command}' 2>/dev/null || true
printf '\nMODULE\n'
lsmod | awk '$1=="ps3stor" {print}'
modinfo ps3stor
printf '\nPARAMETERS\n'
for p in /sys/module/ps3stor/parameters/*; do printf '%s=' "${p##*/}";cat "$p";done
printf '\nBOUND_PCI_DEVICES\n'
for p in /sys/bus/pci/drivers/ps3stor/????:??:??.?; do readlink -f "$p";done
printf '\nMOUNTS_AND_BLOCK_TREE\n'
findmnt -rn -o SOURCE,TARGET
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
printf '\nSYSTEM_DISK_PATH\n'
udevadm info --query=path --name=/dev/sda
printf '\nCONTROLLER\n'
ps3cli /call show all
printf '\nACTIVE_OPERATIONS\n'
for op in bgi init cc;do ps3cli /c1 /vall show "$op";done
printf '\nMODULE_TOOLS\n'
insmod --version
rmmod --version
