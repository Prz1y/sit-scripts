#!/bin/bash
set -eu
base=/root/ps3cli_remaining_20261014
printf '\nRESTORE_HELP\n'
ps3cli /c1 /e65 /s11 insert help
ps3cli /c1 /e65 /s11 set ready help
ps3cli /c1 /d2 show all
printf '\nSET_ONLINE_RESULT\n';cat "$base/work/set_online.txt"
printf '\nPREEXISTING_COUNTER\n';grep -A 4 'Media Error Count' "$base/work/online_before.txt"
printf '\nJBOD_TARGET\n'
ps3cli /c1 /e65 /s7 show all > "$base/work/jbod_target_before.txt"
ps3cli /c1 show patrolread > "$base/work/patrol_options_before.txt"
ps3cli /c1 show patrolread
ps3cli /c1 show all | grep -i -E 'patrol|unconfigured|uncfg|concurrent'