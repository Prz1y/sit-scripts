#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'SYSTEM_SN='; dmidecode -s system-serial-number
printf 'FORMAL_LOOP_COUNT='; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf 'FORMAL_CYCLE_MARKERS\n'; grep -nE 'Test Loops [0-9]+|Test Summary' /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf 'ACTIVE_CTYUN='; pgrep -xc ctyun_cycle_launch.sh
printf 'ACTIVE_FIO='; pgrep -xc fio