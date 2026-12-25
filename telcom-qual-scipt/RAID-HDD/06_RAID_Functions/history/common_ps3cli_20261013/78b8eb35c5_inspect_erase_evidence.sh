#!/bin/bash
set -eu
base=/root/ps3cli_erase_patrol_20261013_1728
printf '\nERASE_EVENTS\n'
grep -in -B 7 -A 12 -E 'eras|patrol' "$base/work/controller_events_current.txt" | tail -180
printf '\nLOGICAL_DEVICE\n'
ps3cli /c1 /v0 show all
printf '\nPHYSICAL_PROGRESS\n'
ps3cli /c1 /e65 /s6 show erase
printf '\nTMUX\n'
command -v tmux