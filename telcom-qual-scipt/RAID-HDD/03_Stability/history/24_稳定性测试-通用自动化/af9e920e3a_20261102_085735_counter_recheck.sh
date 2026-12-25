#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'SYSTEM_SN='; dmidecode -s system-serial-number 2>&1
printf 'BOOT_TIME='; uptime -s 2>&1
printf '\n== FORMAL COUNTER ==\n'; stat -c '%y %s %n' /home/root/202511261/cycle_test/loop_count.log /home/root/202511261/cycle_test/cycle_info.log 2>&1; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf '\n== FORMAL CYCLE MARKERS ==\n'; grep -nE 'Test Loops|Test Summary' /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== FORMAL WORKER END ==\n'; stat -c '%y %s %n' /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log 2>&1; grep -nE 'START=|COMMAND=|EXIT_CODE=|FINISH=|Test Loops|shutdown' /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log 2>&1 | tail -n 20; test -e /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/exit_code.txt && { echo EXIT_FILE_PRESENT; cat /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/exit_code.txt; } || echo EXIT_FILE_MISSING
printf '\n== ACTIVE TEST PROCESSES ==\n'; ps -eo pid,ppid,comm,args | awk '$3=="ctyun_cycle_launch.sh" || $3=="fio" {print}'
printf 'TMUX='; tmux ls 2>&1