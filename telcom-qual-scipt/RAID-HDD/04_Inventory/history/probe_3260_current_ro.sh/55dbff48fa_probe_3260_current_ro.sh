#!/bin/bash
set -u
printf '%s\n' '=== PROBE_IDENTITY ==='
hostname -f 2>/dev/null || hostname
printf 'serial='; dmidecode -s system-serial-number 2>/dev/null || true
printf '%s\n' '=== TEST_PROCESS_CANDIDATES ==='
ps -eo pid,etimes,stat,comm,args --sort=pid | awk 'tolower($0) ~ /fio|ctyun_reboot|cycle_test|stressapptest|badblocks|smartctl|ps3cli|raid.*test/ && tolower($0) !~ /awk/ {print}'
printf '%s\n' '=== TMUX_SESSIONS ==='
tmux ls 2>&1 || true
printf '%s\n' '=== END_INITIAL_PROBE ==='