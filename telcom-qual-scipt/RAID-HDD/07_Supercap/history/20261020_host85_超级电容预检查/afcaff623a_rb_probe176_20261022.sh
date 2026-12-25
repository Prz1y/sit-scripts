#!/bin/bash
set -u
export LC_ALL=C
date -Is
hostname
dmidecode -s system-serial-number
echo '=== controller list ==='
ps3cli show 2>&1 | head -30
echo '=== /c1 controller ==='
ps3cli /c1 show 2>&1 | head -60
echo '=== /c1 all VDs ==='
ps3cli /c1 /vall show all 2>&1 | head -40
echo '=== /c1 all drives ==='
ps3cli /c1 /e65 /sall show 2>&1 | head -80
echo '=== active processes ==='
pgrep -af 'fio|observe|diskwatch' || echo NO_FIO_OR_OBSERVER
tmux ls 2>&1 || true
echo '=== lsblk ==='
lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS,WWN
date -Is
