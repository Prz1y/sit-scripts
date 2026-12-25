#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf '\n== TMUX ==\n'; tmux ls 2>&1
printf '\n== LOOP_COUNT ==\n'; f=/home/root/202511261/cycle_test/loop_count.log; if [ -f "$f" ]; then ls -l "$f"; cat "$f"; else echo MISSING; fi
printf '\n== CYCLE_INFO_TAIL ==\n'; tail -n 30 /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== WORKER_MARKERS ==\n'; grep -nEi 'loop|cycle|fail|error|complete|finished' /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log 2>/dev/null | tail -n 30
printf '\n== ACTIVE_PROCESSES ==\n'; pgrep -af '[c]tyun_cycle_launch.sh|[f]io' 2>&1