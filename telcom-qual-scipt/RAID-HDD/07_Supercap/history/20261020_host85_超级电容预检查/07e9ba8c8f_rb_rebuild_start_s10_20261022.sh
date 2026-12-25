#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
n=$(pgrep -cx fio || true)
[ "$n" = "6" ] || { echo "STOP_FIO_PROCS=$n"; exit 42; }

echo '=== fix watcher (Rebuild state match) ==='
tmux kill-session -t rbwatch 2>/dev/null || true
cat > "$base/watch.sh" <<'EOF'
#!/bin/bash
export LC_ALL=C
base=/root/rb_io_20261022
while true; do
  ts=$(date +%F_%T)
  fion=$(pgrep -cx fio 2>/dev/null || echo 0)
  vdl=$(ps3cli /c1 /vall show all 2>/dev/null | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+' | awk -F'|' '{printf "%s:%s:%s ",$2,$3,$4}')
  pdraw=$(ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:')
  pdl=$(echo "$pdraw" | awk -F'|' '{gsub(/ /,"");printf "%s:%s ",$2,$4}')
  reb=""
  rbslot=$(echo "$pdraw" | awk -F'|' '{gsub(/ /,"");if($4=="Rblld"||$4=="Rebuild")print $2}' | head -1)
  if [ -n "$rbslot" ]; then
    s=${rbslot##*:}
    reb=$(ps3cli /c1 /e65 /s$s show rebuild 2>/dev/null | grep -E '^\|/c1' | tr '\n' ';' | cut -c1-220)
  fi
  dm=$(dmesg 2>/dev/null | wc -l)
  if command -v ipmitool >/dev/null 2>&1; then sel=$(ipmitool sel elist 2>/dev/null | wc -l); else sel=noipmi; fi
  echo "$ts fio=$fion dm=$dm sel=$sel VD[$vdl] PD[$pdl] REB[$reb]" >> "$base/watch.log"
  sleep 20
done
EOF
chmod +x "$base/watch.sh"
tmux new-session -d -s rbwatch "$base/watch.sh"
echo WATCHER_RESTARTED

echo '=== pre-state 65:10 ==='
ps3cli /c1 /e65 /s10 show all | grep -E '^[[:space:]]*\|65:|SN ' | head -4
st=$(ps3cli /c1 /e65 /s10 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:' | awk -F'|' '{gsub(/ /,"",$4);print $4}')
echo "SLOT_STATE=$st"

if [ "$st" = "UBad" ]; then
  echo '--- set good (plain) ---'
  ps3cli /c1 /e65 /s10 set good 2>&1 | tail -3
  st=$(ps3cli /c1 /e65 /s10 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:' | awk -F'|' '{gsub(/ /,"",$4);print $4}')
  echo "SLOT_STATE_AFTER_SETGOOD=$st"
  if [ "$st" != "UGood" ]; then
    echo '--- set good force ---'
    ps3cli /c1 /e65 /s10 set good force 2>&1 | tail -3
    st=$(ps3cli /c1 /e65 /s10 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:' | awk -F'|' '{gsub(/ /,"",$4);print $4}')
    echo "SLOT_STATE_AFTER_FORCE=$st"
  fi
fi
[ "$st" = "UGood" ] || { echo STOP_NOT_UGOOD; exit 1; }

echo '--- start rebuild ---'
ps3cli /c1 /e65 /s10 start rebuild 2>&1 | tail -4
sleep 20
echo '=== post-start states ==='
ps3cli /c1 /e65 /s10 show all | grep -E '^[[:space:]]*\|65:' | head -2
ps3cli /c1 /e65 /s10 show rebuild 2>&1 | grep -E '^\|/c1|Progress'
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '=== SEL tail ==='
ipmitool sel elist 2>&1 | tail -5
echo '=== dmesg delta vs before pull ==='
dmesg > "$base/dmesg_tmp_rb.txt"
diff "$base/dmesg_before_pull.txt" "$base/dmesg_tmp_rb.txt" | grep '^>' | tail -12
date -Is
