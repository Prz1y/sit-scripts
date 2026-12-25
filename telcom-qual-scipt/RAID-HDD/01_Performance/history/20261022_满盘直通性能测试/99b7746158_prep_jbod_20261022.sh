#!/bin/bash
# 满盘直通（JBOD）准备：身份/前置校验 → 12 盘 UGood 转 JBOD → 回读 → 写缓存关闭并核验 → 落基线。
# 只改变磁盘配置状态（可由 ps3cli /c1 /e65 /sx set good force 还原），不写测试数据。
export LC_ALL=C
B=/root/hdd_jbod_20261022
S=/root/raid10i_supercap_20261020
mkdir -p "$B/baseline"
cd "$B" || exit 1
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
echo '=== 0. 复制已上传脚本 ==='
for f in hdd_fio_test.sh hdd_jbod_12.conf smoke_jbod.conf launch_jbod.sh worker_jbod.sh; do
  cp -f "$S/$f" "$B/$f" && echo "COPIED $f" || { echo "MISSING $f"; exit 1; }
done
sha256sum hdd_fio_test.sh hdd_jbod_12.conf smoke_jbod.conf launch_jbod.sh worker_jbod.sh

echo '=== 1. 身份门禁 ==='
sn=$(dmidecode -s system-serial-number | tr -d ' \r\n')
echo "SYSTEM_SN=$sn"
[ "$sn" = "QMR805KC0006A" ] || { echo STOP_IDENTITY; exit 43; }
ps3cli /c1 show > baseline/controller_before.txt
grep -q 'P02010060AS14347' baseline/controller_before.txt || { echo STOP_CARDSN; exit 44; }
grep -q '0000:41:00.1' baseline/controller_before.txt || { echo STOP_PCI; exit 44; }
if pgrep -x fio >/dev/null 2>&1 || pgrep -f '[h]dd_fio_test.sh' >/dev/null 2>&1; then echo STOP_ACTIVE_TEST; exit 45; fi

echo '=== 2. 前置状态：必须 0 VD、12 盘 UGood ==='
ps3cli /c1 /vall show all > baseline/vd_before.txt 2>&1
vd=$(grep -cE '\|\s*[0-9]+/[0-9]+\s*\|' baseline/vd_before.txt || true)
echo VD_ROWS=$vd
[ "$vd" = "0" ] || { echo STOP_VD_PRESENT; exit 46; }
ps3cli /c1 /e65 /sall show > baseline/pd_before.txt 2>&1
ug=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*UGood' baseline/pd_before.txt || true)
echo UGOOD_ROWS=$ug
[ "$ug" = "12" ] || { echo STOP_NOT_12_UG; exit 47; }
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_before.json
cp /proc/mounts baseline/mounts_before.txt
dmesg -T > baseline/dmesg_before.txt 2>/dev/null || true
for f in /sys/bus/pci/devices/0000:41:00.1/current_link_speed /sys/bus/pci/devices/0000:41:00.1/current_link_width; do printf '%s=' "$f"; cat "$f"; done > baseline/pcie_link.txt

echo '=== 3. 12 盘转 JBOD ==='
fail=0
for s in $(seq 4 15); do
  out=$(ps3cli /c1 /e65 /s$s set jbod 2>&1); rc=$?
  echo "SET_JBOD s$s rc=$rc :: $(echo "$out" | tr '\n' ' ' | cut -c1-160)"
  [ "$rc" = "0" ] || fail=$((fail+1))
  echo "$out" >> baseline/set_jbod.log
done
echo "SET_JBOD_FAILURES=$fail"
[ "$fail" = "0" ] || { echo STOP_SET_JBOD_FAILED; exit 48; }

sleep 5
ps3cli /c1 /e65 /sall show > baseline/pd_after.txt 2>&1
ps3cli /c1 /vall show all > baseline/vd_after.txt 2>&1
jb=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*JBOD' baseline/pd_after.txt || true)
echo JBOD_ROWS=$jb
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_after.json
lsblk -o NAME,SIZE,TYPE,MODEL,SERIAL,MOUNTPOINTS
[ "$jb" = "12" ] || { echo STOP_NOT_12_JBOD; exit 49; }

echo '=== 4. 数据盘识别（按容量挑出 12 块 21.8T 盘） ==='
mapfile -t devs < <(lsblk -ln -o NAME,SIZE,TYPE | awk '$3=="disk" && $2=="21.8T" {print "/dev/"$1}')
printf 'DATA_DEVICES=%s\n' "${devs[*]}"
echo "DATA_DEVICE_COUNT=${#devs[@]}"
[ "${#devs[@]}" = "12" ] || { echo STOP_DEVICE_COUNT; exit 50; }

echo '=== 5. 关闭磁盘写缓存并核验 ==='
for d in "${devs[@]}"; do
  before=$(hdparm -W "$d" 2>/dev/null | grep -iE 'write.?cach' || true)
  hdparm -W0 "$d" >/dev/null 2>&1
  after=$(hdparm -W "$d" 2>/dev/null | grep -iE 'write.?cach' || true)
  echo "$d BEFORE[$before] AFTER[$after]" | tee -a baseline/wce.log
done
bad=$(grep -cE 'AFTER\[[^]]*[=:][[:space:]]*1' baseline/wce.log || true)
off=$(grep -cE 'AFTER\[[^]]*[=:][[:space:]]*0' baseline/wce.log || true)
echo "WCE_STILL_ON=$bad WCE_CONFIRMED_OFF=$off"
[ "$bad" = "0" ] || { echo STOP_WCE_ON; exit 51; }
[ "$off" = "12" ] || { echo STOP_WCE_UNVERIFIED; exit 52; }

echo '=== 6. 汇总 ==='
{ echo "PREP_TIME=$(date -Is)"; echo "DATA_DEVICES=${devs[*]}"; echo "JBOD_ROWS=$jb"; echo "WCE_STILL_ON=$bad"; } > prep_summary.txt
cat prep_summary.txt
date -Is
echo PREP_DONE
