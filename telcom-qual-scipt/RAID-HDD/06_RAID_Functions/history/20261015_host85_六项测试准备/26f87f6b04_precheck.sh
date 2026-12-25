#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
run(){ printf '\n[%s] COMMAND=' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@"; local rc=$?; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
run date -Is
serial=$(dmidecode -s system-serial-number)
printf 'SYSTEM_SERIAL=%s\n' "$serial"
[[ "$serial" == 202511261 ]] || exit 41
run hostname
run ip -brief address
run ps -eo pid,comm
run tmux ls || true
run findmnt -rn -o SOURCE,TARGET
run lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
run ps3cli /call show
run ps3cli /c1 show all
run ps3cli /c1 /vall show all
run ps3cli /c1 /eall /sall show all
for op in bgi init cc; do run ps3cli /c1 /vall show "$op"; done
run ps3cli /c1 show patrolread
run ps3cli /c1 /eall /sall show erase
run ps3cli /c1 /eall /sall show rebuild
run ps3cli /c1 /fall show all
