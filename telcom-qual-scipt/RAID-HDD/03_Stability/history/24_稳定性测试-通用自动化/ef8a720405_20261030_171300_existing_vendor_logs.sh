#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== /home/root ==\n'; ls -la /home/root
printf '\n== Existing serial log folder ==\n'; find /home/root/202511261 -maxdepth 4 -printf '%y %s %TY-%Tm-%TdT%TH:%TM:%TS %p\n' 2>&1 | head -250
printf '\n== Existing log folder size ==\n'; du -sh /home/root/202511261 2>&1
printf '\n== Existing candidate test tools ==\n'; find /home/root/202511261 /root -maxdepth 4 -type f \( -name 'ctyun_cycle_launch.sh' -o -name 'ctyun_system_check.sh' -o -name 'ctyun_system_info.sh' \) -printf '%s %TY-%Tm-%TdT%TH:%TM:%TS %p\n' 2>/dev/null | head -80