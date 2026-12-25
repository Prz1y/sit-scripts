#!/bin/bash
set -uo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
for query in '/c1 set foreignautoimport=off help' '/c1 show foreignautoimport help' '/c1 /e0 /s2 delete hotsparedrive help' '/c1 /e0 /s2 add hotsparedrive help'; do
  printf '\nCOMMAND=ps3cli %s\n' "$query"
  ps3cli $query
  printf 'EXIT_CODE=%s\n' "$?"
done
ps3cli /c1 show all | sed -n '/Foreign/,+3p'
