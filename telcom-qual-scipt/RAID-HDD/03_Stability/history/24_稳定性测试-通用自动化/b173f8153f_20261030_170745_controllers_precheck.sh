#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== IDENTITY ==\n'; hostname -f 2>&1 || hostname; dmidecode -s system-manufacturer; dmidecode -s system-product-name; dmidecode -s system-serial-number; uptime -s; cat /proc/sys/kernel/random/boot_id
printf '\n== OCCUPANCY ==\n'; ps -eo pid,ppid,etime,stat,cmd --sort=start_time | grep -E '[f]io|[c]tyun_cycle_launch|[c]ycle_test|[d]isk_stress|[h]dd_stress|[b]adblocks|[m]emtester' || true; tmux ls 2>&1 || true
printf '\n== OS DISKS ==\n'; findmnt -rn -o SOURCE,TARGET; lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL,SERIAL,WWN
printf '\n== CONTROLLERS ==\n'; ps3cli /call show; printf '\n== C1 10i CARD ==\n'; ps3cli /c1 show all; printf '\n== C1 VDS ==\n'; ps3cli /c1 /vall show all; printf '\n== C1 E0 ALL PDS ==\n'; ps3cli /c1 /e0 /sall show all
printf '\n== C3 OTHER CARD VDS (READ ONLY) ==\n'; ps3cli /c3 /vall show all
printf '\n== BMC DRIVE SENSOR / SEL ==\n'; ipmitool sdr elist all | grep -Ei 'BPDISK|Drive|RAID|SAS' || true; ipmitool sel elist | tail -35