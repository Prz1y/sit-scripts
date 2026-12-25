#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'SYSTEM_SN='; dmidecode -s system-serial-number 2>&1
printf 'ROOT_SOURCE='; findmnt -no SOURCE / 2>&1
printf '\n== ACTIVE TEST LOAD ==\n'; ps -eo pid,ppid,args | grep -Ei 'ctyun_cycle_launch|ctyun_reboot|fio|badblocks|stressapptest' | grep -v grep || true
printf '\n== LOOP COUNTER ==\n'; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf '\n== PROFILE CONTINUATION ==\n'; sed -n '80,90p' /etc/profile 2>&1
printf '\n== C1 DISKS ==\n'; ps3cli /c1 /e0 /sall show 2>&1
printf '\n== C3 DISKS ==\n'; ps3cli /c3 /e0 /sall show 2>&1
printf '\n== OS DISK AND DATA DEVICE ENUMERATION ==\n'; lsblk -d -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINT 2>&1
printf '\n== MOUNTS/PARTITIONS ==\n'; lsblk -o NAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINT 2>&1