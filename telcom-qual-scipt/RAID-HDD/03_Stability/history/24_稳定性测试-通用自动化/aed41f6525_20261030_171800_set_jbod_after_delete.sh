#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ctyun_reboot_10i_85_20261030_170745/setup_20261030_171800
mkdir -p "$base"
exec > >(tee -a "$base/set_jbod.log") 2>&1
echo "START=$(date -Is)"
[[ "$(dmidecode -s system-serial-number)" == "202511261" ]] || { echo STOP_WRONG_SYSTEM; exit 41; }
ps3cli /call show > "$base/controllers.txt"
grep -Fq 'P02010060AS19382' "$base/controllers.txt" || { echo STOP_10I_CARD; exit 42; }
grep -Fq 'P02010050AS16100' "$base/controllers.txt" || { echo STOP_18I_CARD; exit 43; }
ps -eo comm | awk '$1 ~ /^(fio|ctyun_cycle_launch|badblocks|memtester|stressapptest)$/ {print; found=1} END {exit !found}' && { echo STOP_ACTIVE_WORKLOAD; exit 44; } || true
run_cli() {
  label=$1; shift
  outfile="$base/${label}.txt"
  echo "COMMAND=$*"
  set +e
  "$@" > "$outfile" 2>&1
  rc=$?
  set -e
  cat "$outfile"
  echo "COMMAND_EXIT=$rc"
  if [[ $rc -ne 0 ]] || grep -Eqi 'Status[[:space:]]*=[[:space:]]*Failure|Command execute failed|Invalid enclosure|Unknown command' "$outfile"; then
    echo "STOP_COMMAND=$label"
    exit 50
  fi
}
run_cli c1_s4_set_good_force ps3cli /c1 /e0 /s4 set good force
for slot in 0 1 2 3 4 5 6 7; do run_cli "c1_s${slot}_set_jbod" ps3cli /c1 /e0 /s${slot} set jbod; done
for slot in 4 5 6 7; do run_cli "c3_s${slot}_set_jbod" ps3cli /c3 /e0 /s${slot} set jbod; done
ps3cli /c1 /e0 /sall show > "$base/c1_pds_after.txt"
ps3cli /c3 /e0 /sall show > "$base/c3_pds_after.txt"
j1=$(grep -Ec '\|[[:space:]]*JBOD[[:space:]]*\|' "$base/c1_pds_after.txt" || true)
j3=$(grep -Ec '\|[[:space:]]*JBOD[[:space:]]*\|' "$base/c3_pds_after.txt" || true)
echo "C1_JBOD=$j1 C3_JBOD=$j3"
[[ "$j1" == 8 && "$j3" == 4 ]] || { echo STOP_JBOD_COUNTS; exit 52; }
lsblk -d -b -o NAME,SIZE,MODEL,SERIAL,WWN | tee "$base/lsblk_data_after.txt"
data_devs=$(lsblk -dn -o NAME,MODEL | awk '$2=="WUH722020CLE604"{print $1}')
data_count=$(printf '%s\n' "$data_devs" | sed '/^$/d' | wc -l)
echo "DATA_DEVICE_COUNT=$data_count"
[[ "$data_count" == 12 ]] || { echo STOP_DATA_DEVICE_COUNT; exit 53; }
for d in $data_devs; do
  n=$(lsblk -nr -o NAME "/dev/$d" | wc -l)
  [[ "$n" == 1 ]] || { echo "STOP_HAS_PARTITIONS_$d"; exit 54; }
  if findmnt -rn -S "/dev/$d" >/dev/null; then echo "STOP_MOUNTED_$d"; exit 55; fi
done
findmnt -rn -o SOURCE,TARGET | tee "$base/mounts_after.txt"
echo "PREP_DONE=12_JBOD"
echo "FINISH=$(date -Is)"