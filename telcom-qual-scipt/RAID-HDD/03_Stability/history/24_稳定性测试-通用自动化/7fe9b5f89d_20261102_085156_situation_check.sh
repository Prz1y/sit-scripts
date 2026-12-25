#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf 'BOOT_TIME='; uptime -s 2>&1
printf '\n== BOOT HISTORY ==\n'; who -b 2>&1; last -x -n 8 2>&1
printf '\n== TEST COUNTERS ==\n'; stat -c '%y %s %n' /home/root/202511261/cycle_test/loop_count.log /home/root/202511261/cycle_test/cycle_info.log 2>&1; cat /home/root/202511261/cycle_test/loop_count.log 2>&1; grep -nE 'Test Loops|Test Summary' /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== FORMAL WORKER FILES ==\n'; find /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200 -maxdepth 1 -type f -printf '%TY-%Tm-%TdT%TH:%TM:%TS %s %f\n' 2>&1 | sort; grep -nE 'START=|COMMAND=|Test Loops|shutdown|EXIT_CODE|FINISH|Warmboot' /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log 2>&1 | tail -n 30
printf '\n== ACTIVE TESTS / LOGINS ==\n'; ps -eo pid,ppid,lstart,args | grep -Ei 'ctyun_cycle_launch|ctyun_reboot|fio|agetty|login' | grep -v grep || true; who -a 2>&1
printf '\n== TTY1 SERVICE ==\n'; systemctl show getty@tty1.service -p ActiveState -p SubState -p ExecStart -p FragmentPath -p DropInPaths 2>&1; systemctl cat getty@tty1.service 2>&1
printf '\n== TTY1 JOURNAL ==\n'; journalctl -b -u getty@tty1.service --no-pager -n 25 2>&1
printf '\n== VENDOR PROFILE RESUME HOOK ==\n'; sed -n '80,90p' /etc/profile 2>&1