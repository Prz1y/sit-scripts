#!/bin/bash
set -u
for command in 'add vd help' '/v2 set help' '/e0/s0 set help' '/e0/s0 start erase help' '/v2 start erase help' 'start patrolread help' 'set patrolread help'; do
 printf '\nCOMMAND_HELP=%s\n' "$command"
 read -r -a args <<< "$command"
 ps3cli /c1 "${args[@]}"
done