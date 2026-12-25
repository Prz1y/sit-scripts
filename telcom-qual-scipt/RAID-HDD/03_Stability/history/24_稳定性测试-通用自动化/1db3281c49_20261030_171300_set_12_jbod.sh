#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/ctyun_reboot_10i_85_20261030_170745/setup_20261030_171300
mkdir -p "$base"
exec > >(tee -a "$base/setup.log") 2>&1
echo "START=$(date -Is)"
[[ "$(dmidecode -s system-serial-number)" == "202511261" ]] || { echo STOP_WRONG_SYSTEM_SN; exit 41; }
ps -eo comm | awk '$1 ~ /^(fio|ctyun_cycle_launch|badblocks|memtester|stressapptest)$/ {print; found=1} END {exit !found}' && { echo STOP_ACTIVE_WORKLOAD; exit 42; } || true
ps3cli /call show > "$base/controllers_before.txt"
grep -Fq 'P02010060AS19382' "$base/controllers_before.txt" || { echo STOP_10I_SERIAL; exit 43; }
grep -Fq 'P02010050AS16100' "$base/controllers_before.txt" || { echo STOP_18I_SERIAL; exit 44; }
ps3cli /c1 /e0 /sall show all > "$base/c1_pds_before.txt"
ps3cli /c3 /e0 /sall show all > "$base/c3_pds_before.txt"
for sn in PPH9YBXP PPH9YENP PPH9X8MP PPHA391P PPHA8U6P PPHA38WP PPH6376P PPHA912P; do grep -Fq "$sn" "$base/c1_pds_before.txt" || { echo "STOP_C1_SN_$sn"; exit 45; }; done
for sn in PPHAB01P PPHAHH9P PPH9YNDP PPHABDGP; do grep -Fq "$sn" "$base/c3_pds_before.txt" || { echo "STOP_C3_SN_$sn"; exit 46; }; done
os_root=$(findmnt -no SOURCE /)
echo "OS_ROOT=$os_root"
[[ "$os_root" == "/dev/mapper/ctyunos-root" ]] || { echo STOP_OS_ROOT_CHANGED; exit 47; }
ps3cli /c1 /vall show all > "$base/c1_vds_before.txt"
vd_rows=$(grep -Ec '^\s*\|\s*[0-9]+/[0-9]+\s*\|' "$base/c1_vds_before.txt" || true)
[[ "$vd_rows" == "1" ]] || { echo "STOP_UNEXPECTED_C1_VD_COUNT=$vd_rows"; exit 48; }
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
run_cli delete_c1_vd0 ps3cli /c1 /v0 del
ps3cli /c1 /vall show all > "$base/c1_vds_after_delete.txt"
if grep -Eq '^\s*\|\s*[0-9]+/[0-9]+\s*\|' "$base/c1_vds_after_delete.txt"; then echo STOP_C1_VD_REMAINS; exit 51; fi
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