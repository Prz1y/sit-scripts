#!/usr/bin/env bash
# 48h 压力轮监控（v3）：每 30 分钟采样；去掉整份事件日志转储（单次 191 MB），只留小样本。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
mkdir -p monitor
[ -f monitor/samples.log ] || echo "# ts fio vd dgrd online dmesg dmesg_err json dir" > monitor/samples.log
while :; do
  ts=$(date -Is)
  fio=$(pgrep -x fio | wc -l)
  d=$(ls -dt hdd_fio_* 2>/dev/null | head -1)
  json=$(ls "$d/json" 2>/dev/null | wc -l)
  dmesg_lines=$(dmesg 2>/dev/null | wc -l)
  dmesg_err=$(dmesg 2>/dev/null | grep -icE 'error|fail|critical' || true)
  ps3cli /c1 /vall show all > monitor/vd_snapshot.txt 2>&1
  ps3cli /c1 /e65 /sall show > monitor/pd_snapshot.txt 2>&1
  vd=$(grep -cE '^\s*\|\s*[0-9]+/[0-9]+\s*\|\s*RAID' monitor/vd_snapshot.txt || true)
  dgrd=$(grep -cE '^\s*\|\s*[0-9]+/[0-9]+\s*\|[^|]*\|\s*Dgrd' monitor/vd_snapshot.txt || true)
  online=$(grep -cE '^\s*\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*Online' monitor/pd_snapshot.txt || true)
  printf '%s fio=%s vd=%s dgrd=%s online=%s dmesg=%s dmesg_err=%s json=%s dir=%s\n' \
    "$ts" "$fio" "$vd" "$dgrd" "$online" "$dmesg_lines" "$dmesg_err" "$json" "$d" >> monitor/samples.log
  dmesg 2>/dev/null | tail -60 > monitor/dmesg_tail.txt
  [ -f monitor/samples.log ] && [ "$(stat -c%s monitor/samples.log)" -gt 2000000 ] && tail -n 2000 monitor/samples.log > monitor/samples.log.tmp && mv monitor/samples.log.tmp monitor/samples.log
  if [ "$fio" = "0" ] && grep -q FORMAL_START state.txt 2>/dev/null && ! grep -q FINISHED state.txt 2>/dev/null; then
    echo "$ts ALERT fio=0 during formal run; dir=$d json=$json" >> monitor/alerts.log
  fi
  if [ "$dgrd" != "0" ]; then
    echo "$ts ALERT degraded VD count=$dgrd" >> monitor/alerts.log
    cp monitor/vd_snapshot.txt "monitor/vd_degraded_$(date +%H%M%S).txt"
  fi
  sleep 1800
done
