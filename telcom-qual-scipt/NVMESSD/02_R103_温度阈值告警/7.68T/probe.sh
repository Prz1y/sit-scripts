#!/bin/bash
set -u
cd -- "$(dirname -- "$0")" || exit 1
exec > r103_threshold_probe.log 2>&1
printf 'start=%s\n' "$(date -Is)"
[ "$(dmidecode -s system-serial-number)" = "9800221307767056" ] || exit 90
if ps -eo comm= | grep -E '^(fio|stress-ng|iperf3|spdk.*|perf)$'; then exit 91; fi
ipmitool sensor get NVMe_F_Max_Temp > r103_sensor_before.txt 2>&1
cat r103_sensor_before.txt
for pattern in 'Upper Non-Critical : 78.000' 'Upper Critical : 79.000' 'Upper Non-Recoverable : 80.000'; do
  normalized=$(tr -s ' ' < r103_sensor_before.txt)
  grep -Fq "$pattern" <<< "$normalized" || exit 92
done
ipmitool sel elist > r103_sel_before.txt 2>&1
restore() {
  printf 'restore_attempt=%s\n' "$(date -Is)"
  ipmitool sensor get NVMe_F_Max_Temp > r103_sensor_pre_restore.txt 2>&1
  if ! grep -Eq 'Upper Non-Critical[[:space:]]*:[[:space:]]*78.000' r103_sensor_pre_restore.txt; then
    ipmitool sensor thresh NVMe_F_Max_Temp unc 78
    printf 'restore_command_rc=%s\n' "$?"
  fi
  ipmitool sensor get NVMe_F_Max_Temp > r103_sensor_restored.txt 2>&1
  cat r103_sensor_restored.txt
  grep -Eq 'Upper Non-Critical[[:space:]]*:[[:space:]]*78.000' r103_sensor_restored.txt || { echo RESTORE_NOT_CONFIRMED; return 94; }
  grep -Eq 'Upper Critical[[:space:]]*:[[:space:]]*79.000' r103_sensor_restored.txt || return 95
  grep -Eq 'Upper Non-Recoverable[[:space:]]*:[[:space:]]*80.000' r103_sensor_restored.txt || return 96
  echo RESTORE_CONFIRMED_78_79_80
}
trap restore EXIT
printf 'command=ipmitool sensor thresh NVMe_F_Max_Temp unc 30\n'
ipmitool sensor thresh NVMe_F_Max_Temp unc 30
r=$?
echo SET_COMMAND_RC:$r
if [ "$r" -eq 0 ]; then sleep 15; fi
ipmitool sensor get NVMe_F_Max_Temp > r103_sensor_after_attempt.txt 2>&1
cat r103_sensor_after_attempt.txt
ipmitool sel elist > r103_sel_after_attempt.txt 2>&1
cat r103_sel_after_attempt.txt
printf 'end=%s\n' "$(date -Is)"
exit "$r"
