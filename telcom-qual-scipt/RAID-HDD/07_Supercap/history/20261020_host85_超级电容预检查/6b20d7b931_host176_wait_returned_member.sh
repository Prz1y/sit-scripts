#!/bin/bash
set -u
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]] || exit 41
for ((i=1;i<=10;i++)); do
  date -Is
  printf 'MEMBER_PROBE=%s\n' "$i"
  output=$(ps3cli /c1 /e65 /s4 show all 2>&1)
  rc=$?
  if [[ "$rc" == 0 ]] && grep -Fq 'SN                   =' <<< "$output"; then
    printf '%s\n' "$output"
    grep -Fq '69HV71RF' <<< "$output" || { echo STOP_UNEXPECTED_DISK_SERIAL; exit 44; }
    echo EXPECTED_SINGLE_MEMBER_DETECTED
    ps3cli /c1 /e65 /sall show
    ps3cli /c1 /fall show all
    ps3cli /c1 /fall import preview
    exit 0
  fi
  echo EXPECTED_MEMBER_NOT_PRESENT
  sleep 5
done
echo WAITING_FOR_SINGLE_MEMBER
exit 2
