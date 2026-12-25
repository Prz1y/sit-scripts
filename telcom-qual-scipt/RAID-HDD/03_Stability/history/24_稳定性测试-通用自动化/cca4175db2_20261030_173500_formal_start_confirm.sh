#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf 'TMUX='; tmux ls 2>&1
printf 'CYCLE_PROCESS_COUNT='; pgrep -fc '[c]tyun_cycle_launch.sh'
printf 'FIO_PROCESS_COUNT='; pgrep -xc fio
f=/root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log
printf '\n== FORMAL WORKER LOG ==\n'; ls -l "$f" 2>&1; tail -25 "$f" 2>&1
printf '\n== CYCLE FILES ==\n'; find /home/root/202511261/cycle_test -maxdepth 1 -type f -printf '%s %f\n' 2>&1 | sort