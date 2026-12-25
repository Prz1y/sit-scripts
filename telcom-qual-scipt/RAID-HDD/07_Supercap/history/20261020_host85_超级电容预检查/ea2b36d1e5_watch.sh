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
