#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf 'BOOT_ID='; cat /proc/sys/kernel/random/boot_id
printf '\n== ALL RELEVANT COUNTER / WORKER FILES ==\n'
find /home/root/202511261 /home/root/202511261_smoke_20261030_172100 /root/ctyun_reboot_10i_85_20261030_170745 -type f \( -name loop_count.log -o -name cycle_info.log -o -name worker.log -o -name '*manifest*' -o -name '*status*' \) -printf '%TY-%Tm-%TdT%TH:%TM:%TS %s %p\n' 2>&1 | sort
printf '\n== LOOP MARKERS IN FORMAL LOGS ==\n'
grep -RhnE 'Test Loops [0-9]+|Warmboot Start|loop_count|LOOP|COMPLETE|FAILED|ERROR' /home/root/202511261/cycle_test /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200 2>/dev/null | tail -n 100
printf '\n== RUNNER PROCESS TABLE ==\n'
ps -eo pid,ppid,lstart,args | grep -Ei 'ctyun_cycle_launch|ctyun_reboot|fio|cycle_test' | grep -v grep || true
printf '\n== SESSION / BOOT RESUME CONFIG ==\n'
ls -la /root/ctyun_reboot_script_v1.8/x86_64 2>&1
printf '\n-- launcher resume references --\n'
grep -nEi 'loop|reboot|resume|boot|rc.local|systemctl|cron|while|trap' /root/ctyun_reboot_script_v1.8/x86_64/ctyun_cycle_launch.sh 2>/dev/null | head -n 120
printf '\n-- scheduled resume references --\n'
grep -RniE 'ctyun_cycle_launch|formal_500|reboot_500_20261030|ctyun_reboot_10i_85_20261030' /etc/rc.local /etc/crontab /etc/cron.d /etc/systemd/system /usr/lib/systemd/system 2>/dev/null | head -n 80
printf '\n== LOG TAILS ==\n'
printf '%s\n' '-- worker.log --'; tail -n 80 /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log 2>&1
printf '%s\n' '-- loop_count.log --'; cat /home/root/202511261/cycle_test/loop_count.log 2>&1
printf '%s\n' '-- cycle_info markers --'; grep -nE 'Test Loops|Warmboot Start|Test Summary' /home/root/202511261/cycle_test/cycle_info.log 2>&1