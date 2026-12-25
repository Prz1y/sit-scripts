#!/bin/bash
# 满盘单盘 RAID0 准备：12 盘 JBOD → UGood → 12 个单盘 RAID0（WT/nora/pdcache=off）→ 回读校验 → 落基线。
# 与 2026-10-15 同轮跑法一致，只改配置状态，不写测试数据。
export LC_ALL=C
B=/root/hdd_raid0_20261022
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
for f in hdd_fio_test.sh hdd_raid0_12.conf smoke_raid0.conf launch_raid0.sh worker_raid0.sh; do
  cp -f "$S/$f" "$B/$f" && echo "COPIED $f" || { echo "MISSING $f"; exit 1; }
done
sha256sum hdd_fio_test.sh hdd_raid0_12.conf smoke_raid0.conf launch_raid0.sh worker_raid0.sh

echo '=== 1. 身份门禁 ==='
sn=$(dmidecode -s system-serial-number | tr -d ' \r\n')
echo "SYSTEM_SN=$sn"
[ "$sn" = "QMR805KC0006A" ] || { echo STOP_IDENTITY; exit 43; }
ps3cli /c1 show > baseline/controller_before.txt
grep -q 'P02010060AS14347' baseline/controller_before.txt || { echo STOP_CARDSN; exit 44; }
grep -q '0000:41:00.1' baseline/controller_before.txt || { echo STOP_PCI; exit 44; }
if pgrep -x fio >/dev/null 2>&1 || pgrep -f '[h]dd_fio_test.sh' >/dev/null 2>&1; then echo STOP_ACTIVE_TEST; exit 45; fi

echo '=== 2. 前置：0 VD、12 盘 JBOD ==='
ps3cli /c1 /vall show all > baseline/vd_before.txt 2>&1
vd=$(grep -cE '\|\s*[0-9]+/[0-9]+\s*\|' baseline/vd_before.txt || true)
echo VD_ROWS=$vd
[ "$vd" = "0" ] || { echo STOP_VD_PRESENT; exit 46; }
ps3cli /c1 /e65 /sall show > baseline/pd_before.txt 2>&1
jb=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*JBOD' baseline/pd_before.txt || true)
echo JBOD_ROWS=$jb
[ "$jb" = "12" ] || { echo STOP_NOT_12_JBOD; exit 47; }
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_before.json
cp /proc/mounts baseline/mounts_before.txt
dmesg -T > baseline/dmesg_before.txt 2>/dev/null || true
for f in /sys/bus/pci/devices/0000:41:00.1/current_link_speed /sys/bus/pci/devices/0000:41:00.1/current_link_width; do printf '%s=' "$f"; cat "$f"; done > baseline/pcie_link.txt

echo '=== 3. JBOD → UGood ==='
fail=0
for s in $(seq 4 15); do
  out=$(ps3cli /c1 /e65 /s$s set good force 2>&1); rc=$?
  echo "SET_GOOD s$s rc=$rc" | tee -a baseline/set_good.log
  [ "$rc" = "0" ] || fail=$((fail+1))
  echo "$out" >> baseline/set_good.log
done
echo "SET_GOOD_FAILURES=$fail"
[ "$fail" = "0" ] || { echo STOP_SET_GOOD_FAILED; exit 48; }
sleep 3
ps3cli /c1 /e65 /sall show > baseline/pd_ugood.txt 2>&1
ug=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*UGood' baseline/pd_ugood.txt || true)
echo UGOOD_ROWS=$ug
[ "$ug" = "12" ] || { echo STOP_NOT_12_UG; exit 49; }

echo '=== 4. 创建 12 个单盘 RAID0 ==='
out=$(ps3cli /c1 add vd each r0 drives=65:4-15 WT nora pdcache=off 2>&1); rc=$?
echo "$out" | tee create.txt
echo "ADD_VD_RC=$rc"
[ "$rc" = "0" ] || { echo STOP_ADD_VD_FAILED; exit 50; }
udevadm settle --timeout=15 || true
sleep 3
ps3cli /c1 show > baseline/controller_after.txt
ps3cli /c1 /vall show all > baseline/vd_after.txt
ps3cli /c1 /e65 /sall show all > baseline/pd_after.txt
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_after.json
lsblk -o NAME,SIZE,TYPE,MODEL,SERIAL,MOUNTPOINTS

echo '=== 5. 回读校验 ==='
vdn=$(grep -cE '^\s*/c1/v[0-9]+:\s*$' baseline/vd_after.txt || true)
optl=$(grep -cE '\|\s*[0-9]+/[0-9]+\s*\|RAID0\s*\|Optl\s*\|' baseline/vd_after.txt || true)
nodes=$(grep -cE 'OS Drive Name\s*= /dev/sd' baseline/vd_after.txt || true)
wce_off=$(grep -cE 'Write Cache\s*= Off' baseline/pd_after.txt || true)
echo "VD_SECTIONS=$vdn RAID0_OPTL=$optl OS_NODES=$nodes PD_WCE_OFF=$wce_off"
[ "$vdn" = "12" ] && [ "$optl" = "12" ] || { echo STOP_VD_NOT_12_OPTL; exit 51; }
[ "$nodes" = "12" ] || { echo STOP_OS_NODES; exit 52; }
[ "$wce_off" = "12" ] || { echo STOP_PD_WCE_NOT_OFF; exit 53; }

{ echo "PREP_TIME=$(date -Is)"; echo "VD_SECTIONS=$vdn"; echo "RAID0_OPTL=$optl"; echo "OS_NODES=$nodes"; echo "PD_WCE_OFF=$wce_off"; } > prep_summary.txt
cat prep_summary.txt
date -Is
echo PREP_DONE
