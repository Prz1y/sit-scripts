#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return "$rc"
}
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e0 /s2 show all | grep -F PPHA391P
ps3cli /c1 /e0 /s3 show all | grep -F PPH9YENP
run ps3cli /c1 /e0 /s3 set good
run ps3cli /c1 /e0 /s3 show
run ps3cli /c1 /fall show
