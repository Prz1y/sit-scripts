#!/bin/bash
set +e
set -o pipefail
export LC_ALL=C
hostip=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -m1 '^10\.8\.149\.85$')
printf 'CAPTURED_AT='; date -Is
printf 'HOST_IP=%s\n' "${hostip:-NOT_MATCHED}"
printf 'SYSTEM_SN='; dmidecode -s system-serial-number 2>&1
run=/root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200
live=/home/root/202511261/cycle_test
archive=/root/ctyun_reboot_script_v1.8/x86_64/202511261-cycle-logs-1793353127.tar.gz
printf '\n== FORMAL MANIFEST ==\n'; cat "$run/manifest.txt" 2>&1
printf '\n== EXACT ARCHIVE PATH ==\n'; stat -c '%y %s %n' "$archive" 2>&1; sha256sum "$archive" 2>&1
printf '\n== LIVE RESULT DIRECTORY ==\n'; find "$live" -maxdepth 1 -type f -printf '%f %s %TY-%Tm-%TdT%TH:%TM:%TS\n' 2>&1 | sort
printf '\n== PER-FILE LIVE VS ARCHIVE HASH ==\n'
for p in "$live"/*; do
  [ -f "$p" ] || continue
  f=${p##*/}
  lh=$(sha256sum "$p" | awk '{print $1}')
  if ah=$(tar -xOzf "$archive" "cycle_test/$f" 2>/dev/null | sha256sum | awk '{print $1}'); then
    if [ "$lh" = "$ah" ]; then printf 'MATCH %s %s\n' "$f" "$lh"; else printf 'DIFF  %s live=%s archive=%s\n' "$f" "$lh" "$ah"; fi
  else
    printf 'ARCHIVE_MEMBER_MISSING %s\n' "$f"
  fi
done
printf '\n== COUNTER AND SUMMARY ==\n'; printf 'LOOP_COUNT='; cat "$live/loop_count.log" 2>&1; grep -nE 'Test Loops|Test Summary|\[(dmesg info|messages|sdr elist|sel elist|disk info|smart info|raid info|eth info|nic info|pcie device)\]' "$live/cycle_info.log" 2>&1