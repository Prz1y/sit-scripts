#!/bin/bash
set +e
export LC_ALL=C
archive=/root/ctyun_reboot_script_v1.8/x86_64/202511261-cycle-logs-1793353127.tar.gz
printf 'CAPTURED_AT='; date -Is
printf 'SYSTEM_SN='; dmidecode -s system-serial-number
printf '\n== FORMAL ARCHIVE ==\n'; ls -l --time-style=long-iso "$archive"; sha256sum "$archive"; tar -tzf "$archive" 2>&1
printf '\n== ARCHIVED LOOP COUNT ==\n'; tar -xOzf "$archive" ./cycle_test/loop_count.log 2>&1 || tar -xOzf "$archive" 202511261/cycle_test/loop_count.log 2>&1
printf '\n== ARCHIVED CYCLE SUMMARY ==\n'; tar -xOzf "$archive" ./cycle_test/cycle_info.log 2>&1 || tar -xOzf "$archive" 202511261/cycle_test/cycle_info.log 2>&1
printf '\n== CURRENT CYCLE LOG ==\n'; cat /home/root/202511261/cycle_test/cycle_info.log 2>&1
printf '\n== CURRENT DISK STRESS LOG ==\n'; tail -n 80 /home/root/202511261/cycle_test/disk_stress.log 2>&1
printf '\n== ARCHIVED ERROR LOG CONTENTS ==\n'; tmp=$(mktemp -d); tar -xzf "$archive" -C "$tmp" 2>/dev/null; find "$tmp" -type f -name 'error_log.zip' -exec unzip -l {} \; 2>&1; find "$tmp" -type f -name 'error_log.zip' -exec unzip -p {} \; 2>&1 | tail -n 120; rm -rf "$tmp"