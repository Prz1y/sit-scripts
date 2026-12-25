#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf 'UPTIME='; uptime -p
printf 'TMUX='; tmux ls 2>&1
printf 'CYCLE_PROCESS_COUNT='; pgrep -fc '[c]tyun_cycle_launch.sh'
printf 'FIO_PROCESS_COUNT='; pgrep -xc fio
printf '\n== RUN OUTPUT FILES ==\n'; find /home/root/202511261/cycle_test -maxdepth 1 -type f -printf '%s %TY-%Tm-%TdT%TH:%TM:%TS %f\n' 2>&1 | sort
printf '\n== LOOP COUNT ==\n'; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf '\n== CYCLE INFO TAIL ==\n'; tail -25 /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== DISK STRESS TAIL ==\n'; tail -15 /home/root/202511261/cycle_test/disk_stress.log 2>&1
printf '\n== LAUNCHER LOG TAIL ==\n'; tail -20 /root/ctyun_reboot_10i_85_20261030_170745/smoke_20261030_172100/worker.log 2>&1