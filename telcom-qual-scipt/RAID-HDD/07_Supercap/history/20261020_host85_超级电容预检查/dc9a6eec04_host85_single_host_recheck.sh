#!/bin/bash
set -u
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  "$@"; rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
}
date -Is
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
echo ACTIVE_TEST_PROCESSES
ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|stressapptest|memtester)$/ {print}'
run ps3cli /c1 show
run ps3cli /c1 /bbu show status
run ps3cli /c3 show
run ps3cli /c3 /bbu show status
run ps3cli /c1 /e0 /sall show
run ps3cli /c1 /vall show
run ps3cli /c3 /vall show
run ps3cli /c1 show preservedcache
date -Is
