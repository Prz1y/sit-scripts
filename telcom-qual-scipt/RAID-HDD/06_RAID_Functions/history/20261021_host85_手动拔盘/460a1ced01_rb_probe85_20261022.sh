#!/bin/bash
set -u
export LC_ALL=C
date -Is
hostname
dmidecode -s system-serial-number
echo '=== controller list ==='
ps3cli show 2>&1 | head -30
for c in /c0 /c1 /c2 /c3; do
  echo "=== $c VDs ==="
  ps3cli $c /vall show all 2>&1 | head -25
  echo "=== $c drives ==="
  ps3cli $c /eall /sall show 2>&1 | head -45
done
echo '=== active processes ==='
pgrep -af 'fio|observe|diskwatch' || echo NO_FIO_OR_OBSERVER
tmux ls 2>&1 || true
date -Is
