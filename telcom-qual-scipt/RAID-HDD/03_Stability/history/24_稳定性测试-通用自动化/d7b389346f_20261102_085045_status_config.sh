#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'SYSTEM_SN='; dmidecode -s system-serial-number 2>&1
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf '\n== FORMAL DIR FILES ==\n'; find /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200 -maxdepth 1 -type f -printf '%TY-%Tm-%TdT%TH:%TM:%TS %s %f\n' 2>&1 | sort
printf '\n== PROFILE STARTUP REFERENCES ==\n'; grep -nEi 'ctyun|cycle|reboot|loop_count|resume|formal_500' /etc/profile /etc/bashrc /root/.bash_profile /root/.bashrc 2>/dev/null || true
printf '\n== CURRENT COUNTER AND COMPLETE LOOP MARKERS ==\n'; cat /home/root/202511261/cycle_test/loop_count.log 2>&1; grep -nE 'Test Loops|Test Summary' /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== EXIT FILE ==\n'; cat /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/exit_code.txt 2>&1
printf '\n== PROCESSES ==\n'; ps -eo pid,ppid,lstart,args | grep -Ei 'ctyun_cycle_launch|ctyun_reboot|fio|cycle_test' | grep -v grep || true