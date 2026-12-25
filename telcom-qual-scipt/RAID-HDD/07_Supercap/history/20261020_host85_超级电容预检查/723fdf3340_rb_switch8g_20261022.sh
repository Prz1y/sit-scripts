#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]

echo '=== gates: RAID1 done + fio alive ==='
st=$(ps3cli /c1 /e65 /s4 show all 2>/dev/null | grep -E '^[[:space:]]*\|65:' | awk -F'|' '{gsub(/ /,"",$4);print $4}')
echo "SLOT_65_4=$st"
[ "$st" = "Online" ] || { echo STOP_R1_NOT_DONE; exit 42; }
vdst=$(ps3cli /c1 /v0 show 2>/dev/null | grep -E '^[[:space:]]*\|0/0' | awk -F'|' '{gsub(/ /,"",$4);print $4}')
echo "VD0_STATE=$vdst"
[ "$vdst" = "Optl" ] || { echo STOP_VD0_NOT_OPTL; exit 42; }
[ "$(pgrep -cx fio)" = "6" ] || { echo STOP_FIO_NOT_6; exit 42; }

echo '=== stop R5/R10 fio only (keep R1) ==='
pkill -f 'filename=/dev/sdc' || true
pkill -f 'filename=/dev/sdd' || true
sleep 3
pgrep -ax fio | grep -oE 'rb_R[0-9]+' | sort | uniq -c
[ "$(pgrep -cx fio)" = "2" ] || { echo STOP_R5R10_FIO_STILL; exit 42; }

echo '=== delete V1 V2 ==='
ps3cli /c1 /v1 del 2>&1 | tail -3
sleep 2
ps3cli /c1 /v2 del 2>&1 | tail -3
sleep 6
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+' || echo NO_VD_LEFT_OK
lsblk -o NAME,SIZE,TYPE,WWN | grep -E 'sd[a-z]' || true

echo '=== recreate 8GB VDs ==='
ps3cli /c1 add vd r5 drives=65:6-9 size=8GB name=RB_R5_8G WB nora 2>&1 | tail -3
ps3cli /c1 add vd r10 drives=65:10-15 size=8GB name=RB_R10_8G WB nora pdperarray=2 2>&1 | tail -3
sleep 6
ps3cli /c1 /vall show all | grep -E '^[[:space:]]*\|[0-9]+/[0-9]+'
echo '--- new OS device names ---'
ps3cli /c1 /v1 show all 2>/dev/null | grep -iE 'OS Drive Name'
ps3cli /c1 /v2 show all 2>/dev/null | grep -iE 'OS Drive Name'
lsblk -o NAME,SIZE,TYPE,WWN

echo '=== new runners (4GiB) ==='
for spec in "R5 /dev/sdc" "R10 /dev/sdd"; do
  set -- $spec
  mnt=$(lsblk -nr -o MOUNTPOINTS "$2" | tr -d '[:space:]')
  [ -z "$mnt" ] || { echo "STOP_MOUNTED $2"; exit 42; }
  cat > "$base/run_fio_$1.sh" <<EOF
#!/bin/bash
export LC_ALL=C
fio --name=rb_$1 --filename=$2 --direct=1 --ioengine=libaio --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --size=4GiB --time_based --runtime=86400 --log_avg_msec=1000 --write_bw_log=$base/rb_$1 --write_iops_log=$base/rb_$1 --output=$base/rb_$1.json --output-format=json
echo "FIO_EXIT=\$? end=\$(date +%F_%T)" > "$base/rb_$1.exit"
EOF
  chmod +x "$base/run_fio_$1.sh"
done
tmux new-window -d -t rbfio -n R5b "$base/run_fio_R5.sh"
tmux new-window -d -t rbfio -n R10b "$base/run_fio_R10.sh"
sleep 12
pgrep -ax fio | grep -oE 'rb_R[0-9]+' | sort | uniq -c
[ "$(pgrep -cx fio)" = "6" ] || { echo STOP_FIO_NOT_6_AFTER; exit 42; }
snap() { awk '$3=="sdb"||$3=="sdc"||$3=="sdd"{print $3,$6,$10}' /proc/diskstats; }
snap > "$base/diskstats_w1.txt"; sleep 6; snap > "$base/diskstats_w2.txt"
awk 'NR==FNR{a[$1]=$2" "$3;next}{split(a[$1],x," ");printf "%s d_read=%d d_write=%d\n",$1,$2-x[1],$3-x[2]}' "$base/diskstats_w1.txt" "$base/diskstats_w2.txt"
date -Is
echo SWITCH_DONE
