#!/bin/bash
set -u
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  "$@"; rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
}
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 41
run ps3cli /c1 /e65 /sall show
run ps3cli /c1 /v0 show all
run ps3cli /c1 show preservedcache
run ps3cli /c1 /bbu show status
run ps3cli /c1 show events type=latest count=40
run ipmitool chassis power status
date -Is
