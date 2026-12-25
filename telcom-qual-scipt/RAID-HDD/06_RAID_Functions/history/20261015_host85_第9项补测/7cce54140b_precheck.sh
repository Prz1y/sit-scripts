#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
run(){ printf '\n[%s] COMMAND=' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@"; local rc=$?; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return "$rc"; }
run date -Is
run ipmitool lan print
run ps -eo pid,comm
run tmux ls || true
run findmnt -rn -o SOURCE,TARGET
run lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
run ps3cli /c1 show all
run ps3cli /c1 /vall show all
run ps3cli /c1 /e0 /sall show all
for op in init cc bgi; do run ps3cli /c1 /vall show "$op"; done
run ps3cli /c1 /e0 /sall show erase
run ps3cli /c1 /e0 /sall show rebuild
run ps3cli /c1 show patrolread
run ps3cli /c1 /e0 /s2 start erase help
run ps3cli /c1 /v0 start patrolread help
run ps3cli /c1 set patrolread help
run ps3cli /c1 /e0 /s2 start patrolread help
