#!/bin/bash
set -eu
base=/root/ps3cli_erase_patrol_20261013_1728
awk 'BEGIN{RS="\n\n"} /2026-10-13 09:3/ && /[Ee]rase/ && !/progress/ {print $0 "\n"}' "$base/work/controller_events_current.txt" | tee "$base/work/logical_erase_events.txt"
printf '\nPATROL_HELP\n'
ps3cli /c1 start patrolread help
printf '\nLOGICAL_PATROL_HELP\n'
ps3cli /c1 /v0 start patrolread help