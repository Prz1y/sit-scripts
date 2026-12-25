#!/bin/bash
set -u
export LC_ALL=C
base=/root/ps3cli_remaining_20261014
exec > >(tee "$base/jbod_alternative_terminal_raw.txt") 2>&1
printf '\nSANITIZE_QUERY_HELP\n';ps3cli /c1 /e65 /s7 show sanitize help
printf '\nSANITIZE_START\n'
ps3cli /c1 /e65 /s7 start sanitize overwrite overwritecount=1 | tee "$base/work/jbod_sanitize_start.txt"
echo "${PIPESTATUS[0]}" > "$base/work/jbod_sanitize_start.exit"
ps3cli /c1 /e65 /s7 show sanitize | tee "$base/work/jbod_sanitize_status.txt"
printf '\nPATROL_CONFIGURATION_BASELINE\n'
ps3cli /c1 show patrolread help
printf '\nUNC_CONFIGURED_AREA_CONTROL\n'
ps3cli /c1 show patrolread uncfgareas