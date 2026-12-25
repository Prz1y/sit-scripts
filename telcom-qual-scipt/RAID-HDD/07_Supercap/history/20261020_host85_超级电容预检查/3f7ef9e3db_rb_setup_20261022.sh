#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
mkdir -p "$base"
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
if tmux has-session -t rbfio 2>/dev/null || tmux has-session -t rbwatch 2>/dev/null; then
  echo STOP_TMUX_SESSION_EXISTS; exit 42
fi
vdcount=$(ps3cli /c1 /vall show all 2>/dev/null | grep -cE '^\|[0-9]+/[0-9]+' || true)
if [ "$vdcount" != "0" ]; then echo "STOP_VD_PRESENT=$vdcount"; exit 42; fi
rows=$(ps3cli /c1 /e65 /sall show 2>/dev/null | grep -cE '^\|65:' || true)
ug=$(ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^\|65:' | grep -c ' UGood ' || true)
foreign=$(ps3cli /c1 show foreign 2>/dev/null | grep -ci 'foreign' || true)
echo "DRIVE_ROWS=$rows UGOOD_ROWS=$ug FOREIGN_HINT_LINES=$foreign"
[ "$rows" = "12" ] && [ "$ug" = "12" ]

echo '=== create VDs ==='
run ps3cli /c1 add vd r1 drives=65:4-5 size=32GB name=RB_R1 WB nora
run ps3cli /c1 add vd r5 drives=65:6-9 size=32GB name=RB_R5 WB nora
run ps3cli /c1 add vd r10 drives=65:10-15 size=32GB name=RB_R10 WB nora

echo '=== verify VDs ==='
ps3cli /c1 /vall show all
for v in 0 1 2; do
  echo "--- /v$v ---"
  ps3cli /c1 /v$v show all | grep -E 'RAID|State|Name|NAA|Size|Optl|Dgrd|Onl|Drives'
  ps3cli /c1 /v$v show init || true
done

sleep 8
echo '=== OS devices ==='
lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS,WWN
for d in /dev/sd[b-z]; do
  [ -b "$d" ] || continue
  echo "$d mounts=[$(lsblk -nr -o MOUNTPOINTS "$d" | tr -d '[:space:]')] wwn=$(lsblk -nr -o WWN "$d")"
done
echo '=== dmesg tail after create ==='
dmesg --time-format iso 2>/dev/null | tail -8 || dmesg | tail -8
date -Is
