#!/bin/bash
# 修正版收尾校验：12 盘 JBOD + 0 VD + 12 个数据盘 + 写缓存 Off（逐盘实测，不再依赖上一步日志格式）。
export LC_ALL=C
B=/root/hdd_jbod_20261022
cd "$B" || exit 1
date -Is
ps3cli /c1 /e65 /sall show > baseline/pd_after.txt 2>&1
ps3cli /c1 /vall show all > baseline/vd_after.txt 2>&1
jb=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*JBOD' baseline/pd_after.txt || true)
vd=$(grep -cE '\|\s*[0-9]+/[0-9]+\s*\|' baseline/vd_after.txt || true)
echo "JBOD_ROWS=$jb VD_ROWS=$vd"

mapfile -t devs < <(lsblk -ln -o NAME,SIZE,TYPE | awk '$3=="disk" && $2=="21.8T" {print "/dev/"$1}')
echo "DATA_DEVICE_COUNT=${#devs[@]} :: ${devs[*]}"

: > baseline/wce.log
bad=0
off=0
for d in "${devs[@]}"; do
  before=$(hdparm -W "$d" 2>/dev/null | grep -iE 'write.?cach' || true)
  hdparm -W0 "$d" >/dev/null 2>&1
  after=$(hdparm -W "$d" 2>/dev/null | grep -iE 'write.?cach' || true)
  line="$d BEFORE[$before] AFTER[$after]"
  echo "$line" | tee -a baseline/wce.log
  if echo "$after" | grep -qE '[=:][[:space:]]*0'; then off=$((off+1)); fi
  if echo "$after" | grep -qE '[=:][[:space:]]*1'; then bad=$((bad+1)); fi
done
echo "WCE_STILL_ON=$bad WCE_CONFIRMED_OFF=$off"

[ "$jb" = "12" ] || { echo STOP_NOT_12_JBOD; exit 49; }
[ "$vd" = "0" ] || { echo STOP_VD_PRESENT; exit 46; }
[ "${#devs[@]}" = "12" ] || { echo STOP_DEVICE_COUNT; exit 50; }
[ "$bad" = "0" ] && [ "$off" = "12" ] || { echo STOP_WCE_UNVERIFIED; exit 52; }

{ echo "PREP_TIME=$(date -Is)"; echo "DATA_DEVICES=${devs[*]}"; echo "JBOD_ROWS=$jb"; echo "VD_ROWS=$vd"; echo "WCE_CONFIRMED_OFF=$off"; } > prep_summary.txt
cat prep_summary.txt
date -Is
echo PREP_DONE
