#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf 'UPTIME='; uptime -p
printf 'TMUX='; tmux ls 2>&1
printf 'CYCLE_PROCESS_COUNT='; pgrep -fc '[c]tyun_cycle_launch.sh'
printf 'FIO_PROCESS_COUNT='; pgrep -xc fio
printf '\n== LOOP ==\n'; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf '\n== CYCLE INFO TAIL ==\n'; tail -30 /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== DISK STRESS TAIL ==\n'; tail -8 /home/root/202511261/cycle_test/disk_stress.log 2>&1
printf '\n== OUTPUT ARCHIVES ==\n'; ls -l /root/ctyun_reboot_script_v1.8/x86_64/202511261-cycle-logs-*.tar.gz 2>&1
printf '\n== WORKER LOG TAIL ==\n'; tail -10 /root/ctyun_reboot_10i_85_20261030_170745/smoke_20261030_172100/worker.log 2>&1