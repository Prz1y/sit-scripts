#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then echo STOP_FIO_RUNNING; exit 42; fi

echo '=== current VDs ==='
ps3cli /c1 /vall show all

echo '=== add vd help ==='
ps3cli /c1 add help 2>&1 | head -80 || true

echo '=== try r10 with pdperarray=2 on 65:10-15 ==='
ps3cli /c1 add vd r10 drives=65:10-15 size=32GB name=RB_R10 WB nora pdperarray=2 2>&1 | tail -8
if ps3cli /c1 /v2 show all 2>/dev/null | grep -q 'RB_R10'; then
  echo R10_CREATED_PDPERARRAY2
else
  echo R10_FALLBACK_4DISK
  ps3cli /c1 add vd r10 drives=65:10-13 size=32GB name=RB_R10 WB nora pdperarray=2 2>&1 | tail -8
  ps3cli /c1 /v2 show all 2>/dev/null | grep -q 'RB_R10' || { echo R10_CREATE_FAILED; exit 1; }
  echo R10_CREATED_4DISK
fi

echo '=== verify all VDs ==='
ps3cli /c1 /vall show all
for v in 0 1 2; do
  echo "--- /v$v ---"
  ps3cli /c1 /v$v show all | grep -E 'Name|State|Size|NAA|PDs for|^\s*\|65:'
  echo "init:"; ps3cli /c1 /v$v show init 2>&1 | tail -4
done

sleep 8
echo '=== OS devices ==='
lsblk -o NAME,SIZE,TYPE,MOUNTPOINTS,WWN
date -Is
