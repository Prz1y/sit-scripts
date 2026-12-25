#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_20261020
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return "$rc"
}
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then echo STOP_FIO_RUNNING; exit 42; fi
[[ -s "$base/baseline/volumes.txt" ]]
[[ -s "$base/baseline/drives_e65.txt" ]]
ps3cli /c1 /e65 /s4 show all | grep -F '69HV71RF'
ps3cli /c1 /e65 /s5 show all | grep -F '66JP3XUL'
ps3cli /c1 /v0 show all | grep -F '226300015512cea1'
ps3cli /c1 /v1 show all | grep -F '223b000155dd8777'
for device in /dev/sdb /dev/sdc; do
  [[ -z $(lsblk -nr -o MOUNTPOINTS "$device" | tr -d '[:space:]') ]]
  if fuser "$device" 2>/dev/null; then echo STOP_DEVICE_IN_USE; exit 43; fi
done
run ps3cli /c1 /v1 del
run ps3cli /c1 /v0 del
run ps3cli /c1 add vd r1 drives=65:4-5 size=32GB name=SC13_POWERLOSS pdcache=off WB nora
run ps3cli /c1 /v0 set autobgi=off
run ps3cli /c1 /v0 show all
run ps3cli /c1 /v0 show autobgi
run ps3cli /c1 /v0 show init
run ps3cli /c1 /v0 show bgi
run ps3cli /c1 show preservedcache
run ps3cli /c1 /vall show all
date -Is
