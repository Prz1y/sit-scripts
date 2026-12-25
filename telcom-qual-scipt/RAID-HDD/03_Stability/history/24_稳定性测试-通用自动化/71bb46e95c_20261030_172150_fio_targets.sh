#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf '\n== FIO COMMANDS ==\n'; ps -eo pid,ppid,etime,comm,args | awk '$4=="fio"{print}' | head -40
printf '\n== FIO COUNTS BY DEVICE ARG ==\n'; ps -eo comm,args | awk '$1=="fio"{print}' | grep -oE '/dev/sd[a-z]+' | sort | uniq -c
printf '\n== STRESS LOG TAIL ==\n'; tail -20 /root/ctyun_reboot_10i_85_20261030_170745/smoke_20261030_172100/worker.log 2>&1