#!/bin/bash
set +e
archive=/root/ctyun_reboot_script_v1.8/x86_64/202511261-cycle-logs-1793353127.tar.gz
printf 'CAPTURED_AT='; date -Is
printf 'ARCHIVE_SHA256='; sha256sum "$archive"
printf '\n== ARCHIVED LOOP COUNT ==\n'; tar -xOzf "$archive" cycle_test/loop_count.log 2>&1
printf '\n== ARCHIVED CYCLE INFO ==\n'; tar -xOzf "$archive" cycle_test/cycle_info.log 2>&1
printf '\n== ARCHIVED ERROR LOG ==\n'; tar -xOzf "$archive" cycle_test/error_log.zip > /tmp/20261102_formal_error_log.zip && unzip -l /tmp/20261102_formal_error_log.zip 2>&1; rm -f /tmp/20261102_formal_error_log.zip