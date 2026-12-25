#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== ROOT LOGIN SHELL ==\n'; getent passwd root | awk -F: '{print "USER=" $1 " SHELL=" $7}'; grep -nE 'profile|bashrc|ctyun|tty1' /root/.bash_profile /root/.bashrc /etc/profile 2>&1 | tail -n 35
printf '\n== TTY1 LOGIN PROCESS ==\n'; ps -p 3356 -o pid,ppid,comm,args,stat,tty,lstart 2>&1; readlink /proc/3356/exe 2>&1; readlink /proc/3356/fd/0 2>&1; pgrep -aP 3356 2>&1
printf '\n== CURRENT BOOT CTTY/WORKLOAD ==\n'; who -a 2>&1; ps -eo pid,ppid,tty,lstart,args | grep -Ei 'ctyun_cycle_launch|ctyun_reboot|fio|Warmboot|agetty|login -- root' | grep -v grep || true
printf '\n== CURRENT BOOT LOG MENTIONS ==\n'; journalctl -b --no-pager --since '2026-10-30 17:44:00' --until '2026-10-30 18:00:00' 2>&1 | grep -Ei 'ctyun|Warmboot|cycle|loop_count|root login|tty1|bash|shutdown' | tail -n 80