#!/bin/bash
# 48h 压力测试准备：12 个单盘 RAID0 → 删除 → 建 4 个 VD 覆盖 RAID0/1/5/10 → 回读校验 → 基线。
export LC_ALL=C
B=/root/hdd_stress_20261022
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
for f in hdd_fio_test.sh hdd_stress_48h_4raid.conf smoke_stress.conf launch_stress.sh worker_stress.sh watch_stress.sh; do
  cp -f "$S/$f" "$B/$f" && echo "COPIED $f" || echo "OPTIONAL_MISSING $f"
done
sha256sum hdd_fio_test.sh hdd_stress_48h_4raid.conf 2>/dev/null

echo '=== 1. 身份门禁 ==='
sn=$(dmidecode -s system-serial-number | tr -d ' \r\n')
echo "SYSTEM_SN=$sn"
[ "$sn" = "QMR805KC0006A" ] || { echo STOP_IDENTITY; exit 43; }
ps3cli /c1 show > baseline/controller_before.txt
grep -q 'P02010060AS14347' baseline/controller_before.txt || { echo STOP_CARDSN; exit 44; }
if pgrep -x fio >/dev/null 2>&1 || pgrep -f '[h]dd_fio_test.sh' >/dev/null 2>&1; then echo STOP_ACTIVE_TEST; exit 45; fi

echo '=== 2. 现状快照 ==='
ps3cli /c1 /vall show all > baseline/vd_before.txt 2>&1
ps3cli /c1 /e65 /sall show > baseline/pd_before.txt 2>&1
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_before.json
dmesg -T > baseline/dmesg_before.txt 2>/dev/null || true
for f in /sys/bus/pci/devices/0000:41:00.1/current_link_speed /sys/bus/pci/devices/0000:41:00.1/current_link_width; do printf '%s=' "$f"; cat "$f"; done > baseline/pcie_link.txt

echo '=== 3. 删除现有 VD（从最大索引往前删，避免重编号） ==='
fail=0
for i in $(seq 1 24); do
  ps3cli /c1 /vall show all > /tmp/vd_cur.txt 2>&1
  mapfile -t vds < <(grep -oE '/c1/v[0-9]+:' /tmp/vd_cur.txt | sed 's|/c1/v||; s|:||')
  [ "${#vds[@]}" -eq 0 ] && break
  max=$(printf '%s\n' "${vds[@]}" | sort -n | tail -1)
  out=$(ps3cli /c1 /v$max del 2>&1); rc=$?
  echo "DEL_VD v$max rc=$rc :: $(echo "$out" | tr '\n' ' ' | cut -c1-120)" | tee -a baseline/delete_vd.log
  [ "$rc" = "0" ] || { fail=$((fail+1)); break; }
done
echo "DEL_FAILURES=$fail"
[ "$fail" = "0" ] || { echo STOP_DEL_FAILED; exit 46; }
sleep 4
ps3cli /c1 /vall show all > baseline/vd_cleared.txt 2>&1
left=$(grep -cE '\|\s*[0-9]+/[0-9]+\s*\|' baseline/vd_cleared.txt || true)
echo "VD_REMAIN=$left"
[ "$left" = "0" ] || { echo STOP_VD_REMAIN; exit 46; }
ps3cli /c1 /e65 /sall show > baseline/pd_unconfigured.txt 2>&1
ug=$(grep -cE '\|\s*65:[0-9]+\s*\|\s*[0-9]+\s*\|\s*UGood' baseline/pd_unconfigured.txt || true)
echo UGOOD_ROWS=$ug
[ "$ug" = "12" ] || { echo STOP_NOT_12_UG_AFTER_DELETE; exit 47; }

echo '=== 4. 建 4 个 VD（RAID0/1/5/10） ==='
run ps3cli /c1 add vd r0 drives=65:4-5 WT nora pdcache=off name=R0_2D
run ps3cli /c1 add vd r1 drives=65:6-7 WT nora pdcache=off name=R1_2D
run ps3cli /c1 add vd r5 drives=65:8-11 WT nora pdcache=off name=R5_4D
run ps3cli /c1 add vd r10 drives=65:12-15 WT nora pdcache=off pdperarray=2 name=R10_4D
udevadm settle --timeout=20 || true
sleep 5

echo '=== 5. 回读校验 ==='
ps3cli /c1 /vall show all > baseline/vd_after.txt 2>&1
ps3cli /c1 /e65 /sall show all > baseline/pd_after.txt 2>&1
lsblk -J -o NAME,TYPE,SIZE,MOUNTPOINTS,SERIAL > baseline/lsblk_after.json
python3 - <<'PY'
import json, re
from pathlib import Path
v = Path('baseline/vd_after.txt').read_text()
p = Path('baseline/pd_after.txt').read_text()
secs = re.split(r'^\s*/c1/v(\d+):\s*$', v, flags=re.M)
print('VD_SECTIONS', (len(secs) - 1) // 2)
assert (len(secs) - 1) // 2 == 4, 'expected 4 VDs'
want = {'RAID0': 2, 'RAID1': 2, 'RAID5': 4, 'RAID10': 4}
got = {}
nodes = []
for i in range(1, len(secs), 2):
    vid, body = secs[i], secs[i + 1]
    m = re.search(r'^\s*\|\d+/\d+\s*\|(RAID0|RAID1|RAID5|RAID10)\s*\|(\w+)\s*\|', body, re.M)
    assert m, vid
    level, state = m.group(1), m.group(2)
    assert state == 'Optl', (vid, state)
    members = re.findall(r'^\s*\|65:(\d+)\s*\|\d+\s*\|\s*Online\s*\|', body, re.M)
    got[level] = len(members)
    node = re.search(r'OS Drive Name\s*= (/dev/\S+)', body).group(1)
    nodes.append((vid, level, node, len(members), re.search(r'\|\s*\d+/\d+\s*\|\S+\s*\|\S+\s*\|\S+\s*\|\S+\s*\|[^|]*\|[^|]*\|[^|]*\|([^|]+)\|', body)))
print('GOT', got, 'NODES', nodes)
assert got == want, (got, want)
assert len({n[2] for n in nodes}) == 4
print('PD_WCE_OFF', len(re.findall(r'Write Cache\s*= Off', p)))
assert len(re.findall(r'Write Cache\s*= Off', p)) == 12
print('VD_PASS')
PY
rc=$?
[ "$rc" = "0" ] || { echo STOP_VD_VERIFY; exit 48; }

lsblk -o NAME,SIZE,TYPE,MODEL,SERIAL,MOUNTPOINTS
echo '=== 6. 关闭自动 BGI（避免后台初始化干扰压测），记录原值 ==='
ps3cli /c1 show autobgi 2>&1 | tee baseline/autobgi_before.txt
ps3cli /c1 set autobgi=off 2>&1 | tee baseline/autobgi_set.txt

printf 'PREP_TIME=%s\n' "$(date -Is)" > prep_summary.txt
date -Is
echo PREP_DONE
