#!/bin/bash
# 随机读基础性能测试
# 用法: bash Pangu_rand_read.sh <盘> [起始offset(G)]     例: bash Pangu_rand_read.sh nvme4n1 100
# 每个用例独占一个 SIZE_G（默认 50G）区间（外层 bs，内层 qd），区间逐个后移 SIZE_G
# 例(起始 100G)：bs=2097152 qd=32 → 100G~150G ; bs=2097152 qd=64 → 150G~200G ; bs=1048576 qd=32 → 200G~250G ; ...
# 延迟分位点: 25 50 90 99 99.9 99.99 99.999 99.9999 (fio 自动选单位，结果中记录单位列)

# ============ 系统盘保护（写盘 / format 前必查）============
# 三层校验：① 是 nvme 设备 ② 未被挂载 ③ 不是系统盘（根/boot 所在物理盘）
assert_not_sysdisk() {
  local d="${1#/dev/}"; d="${d%%/*}"
  local D="/dev/$d"
  [ -b "$D" ] || { echo "[保护] 拒绝：$D 不存在"; return 1; }
  case "$d" in
    nvme*) ;;
    *) echo "[保护] 拒绝：只接受 nvme 设备，收到 '$d'（系统盘可能是 sda/sdb/sdc）"; return 1 ;;
  esac
  if grep -q "^$D" /proc/mounts 2>/dev/null; then
    echo "[保护] 拒绝：$D 已挂载"; return 1
  fi
  if command -v lsblk >/dev/null 2>&1; then
    if lsblk -nro MOUNTPOINT "$D" 2>/dev/null | grep -q '[^[:space:]]'; then
      echo "[保护] 拒绝：$D 有分区被挂载"; return 1
    fi
    local rp
    rp=$(lsblk -no PKNAME "$(findmnt -no SOURCE / 2>/dev/null)" 2>/dev/null | head -1)
    if [ -n "$rp" ] && [ "$d" = "$rp" ]; then
      echo "[保护] 拒绝：$D 是系统盘（根分区所在物理盘）"; return 1
    fi
    local bp
    bp=$(lsblk -no PKNAME "$(findmnt -no SOURCE /boot 2>/dev/null)" 2>/dev/null | head -1)
    if [ -n "$bp" ] && [ "$d" = "$bp" ]; then
      echo "[保护] 拒绝：$D 是系统盘（/boot 所在物理盘）"; return 1
    fi
  fi
  return 0
}
# ==========================================================

# ============ 测试前信息收集（smartctl / nvme list / lspci）============
# ★ 必须在 format 或 setup.sh(vfio/uio 绑定)【之前】调用
#    盘一旦绑走就从内核态消失，smartctl / nvme list / BDF 全部取不到
collect_pre_test_info() {
  local OUT=$1; shift
  local DISKS=""
  if [ $# -gt 0 ]; then DISKS="$*"
  else DISKS=$(ls /dev/nvme*n1 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ' '); fi
  local IDIR="$OUT/info"
  mkdir -p "$IDIR" 2>/dev/null || return 0
  local TS; TS=$(date '+%F %T')

  command -v nvme >/dev/null 2>&1 && {
    { echo "# nvme list @ $TS"; echo; nvme list 2>&1; } > "$IDIR/nvme_list.txt"; }
  command -v lspci >/dev/null 2>&1 && {
    { echo "# lspci NVMe/存储控制器 @ $TS"; echo
      lspci -nn 2>/dev/null | grep -iE 'non-volatile|nvme|0108|0107|0106'; } > "$IDIR/lspci_nvme.txt"
    { echo "# lspci -nn 全量 @ $TS"; echo; lspci -nn 2>/dev/null; } > "$IDIR/lspci_full.txt"
    { echo "# lspci -vv 链路状态 @ $TS"; echo
      lspci -vv 2>/dev/null | grep -A2 -iE 'Non-Volatile memory controller|0108' | grep -E '^[0-9a-f]|LnkCap|LnkSta'; } > "$IDIR/lspci_link.txt"; }

  {
    printf "%-11s %-30s %-20s %-14s %-5s %-9s %-16s %s\n" \
      "盘名" "型号" "SN" "BDF" "NUMA" "容量" "链路" "驱动"
    printf -- "----------------------------------------------------------------------------------------------------------------\n"
  } > "$IDIR/summary.txt"

  local d
  for d in $DISKS; do
    [ -b "/dev/$d" ] || continue
    local dev="/sys/block/$d/device" pci="/sys/block/$d/device/device"

    command -v smartctl >/dev/null 2>&1 && {
      { echo "# smartctl @ $TS"; echo
        echo "===== smartctl -i /dev/$d ====="; smartctl -i "/dev/$d" 2>&1; echo
        echo "===== smartctl -a /dev/$d ====="; smartctl -a "/dev/$d" 2>&1
      } > "$IDIR/smartctl_${d}.txt"; }
    command -v nvme >/dev/null 2>&1 && {
      { echo "# nvme smart-log /dev/$d @ $TS"; echo; nvme smart-log "/dev/$d" 2>&1; } > "$IDIR/smart_${d}.txt"
      { echo "# nvme id-ctrl /dev/$d @ $TS"; echo; nvme id-ctrl "/dev/$d" 2>&1; } > "$IDIR/idctrl_${d}.txt"; }

    local mn sn bdf numa sz sp wd drv bytes ls_
    mn=$(cat "$dev/model" 2>/dev/null | xargs)
    sn=$(cat "$dev/serial" 2>/dev/null | xargs)
    bdf=$(cat "$dev/address" 2>/dev/null)
    [ -z "$bdf" ] && bdf=$(basename "$(readlink -f "$pci" 2>/dev/null)" 2>/dev/null)
    numa=$(cat "$pci/numa_node" 2>/dev/null | xargs)
    case "$numa" in ""|-1) numa=$(cat "$dev/numa_node" 2>/dev/null | xargs);; esac
    case "$numa" in ""|-1) numa="?";; esac
    bytes=$(blockdev --getsize64 "/dev/$d" 2>/dev/null)
    if [ -n "$bytes" ] && [ "$bytes" -gt 0 ] 2>/dev/null; then
      sz=$(awk -v b="$bytes" 'BEGIN{printf "%.2fT", b/1000/1000/1000/1000}')
    else
      sz=$(lsblk -dno SIZE "/dev/$d" 2>/dev/null | xargs); sz=${sz:-?}
    fi
    sp=$(cat "$pci/current_link_speed" 2>/dev/null | xargs)
    wd=$(cat "$pci/current_link_width" 2>/dev/null | xargs)
    [ -z "$wd" ] && wd=$(cat "$dev/current_link_width" 2>/dev/null | xargs)
    if [ -z "$sp" ] || echo "$sp" | grep -qi unknown; then
      ls_=$(lspci -vv -s "${bdf#0000:}" 2>/dev/null | grep -i 'LnkSta:' | head -1)
      [ -n "$ls_" ] && sp=$(echo "$ls_" | sed -n 's/.*Speed \([0-9.]*GT\/s\).*/\1/p')
      local w2; w2=$(echo "$ls_" | sed -n 's/.*Width \(x[0-9]*\).*/\1/p')
      [ -n "$w2" ] && wd="${w2#x}"
    fi
    local link
    case "$sp" in ""|*Unknown*|*unknown*) link="x${wd:-?}";; *) link="${sp} x${wd:-?}";; esac
    drv=$(basename "$(readlink -f "$pci/driver" 2>/dev/null)" 2>/dev/null)
    case "$drv" in ""|driver) drv=$(basename "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null);; esac
    drv=${drv:-?}

    printf "%-11s %-30s %-20s %-14s %-5s %-9s %-16s %s\n" \
      "$d" "${mn:-?}" "${sn:-?}" "${bdf:-?}" "$numa" "$sz" "$link" "$drv" >> "$IDIR/summary.txt"
  done
  echo "[信息] 测试前信息已收集 → $IDIR/ （$(ls "$IDIR" 2>/dev/null | wc -l) 个文件）"
}
# ========================================================================

set -u

DEV="${1:?用法: $0 <盘> [起始offset(G)]}"; DEV="${DEV#/dev/}"
OFFSET_G="${2:-100}"
SIZE_G=50
RUNTIME=200
GROUP_WAIT=10
QD_LIST="32 64"
BS_LIST="2097152 1048576 524288 262144 131072 65536 32768 16384 8192 4096 512"
PCT_LIST="25:50:90:99:99.9:99.99:99.999:99.9999"
PCTS="25.0000 50.0000 90.0000 99.0000 99.9000 99.9900 99.9990 99.9999"

P="$(cd "$(dirname "$0")" && pwd)"
MN=$(cat "/sys/block/$DEV/device/model" 2>/dev/null | xargs | tr -d ' ')   # 型号(MN)，去空格
[ -z "$MN" ] && MN="unknown"
LOG="$P/randread_${DEV}-${MN}_off${OFFSET_G}G_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$LOG"

# ===== 测试前信息收集（在 format / 绑定 vfio 之前 ✓）=====
mkdir -p "$LOG" 2>/dev/null
collect_pre_test_info "$LOG" ${DEV:-} 2>/dev/null || true
# =======================================================

R="$LOG/result_${DEV}-${MN}.txt"; : > "$R"

gp() {   # 取指定分位点的 clat 延迟
  local pe v
  pe=$(echo "$1" | sed 's/\./\\./g')
  v=$(grep -oE "${pe}0*th=\[ *[0-9]+" "$2" | tail -1 | grep -oE '[0-9]+$')
  echo "${v:-NA}"
}

# 过滤掉不是逻辑扇区整数倍的 bs（O_DIRECT 会返回 EINVAL）
LBS=$(cat "/sys/block/$DEV/queue/logical_block_size" 2>/dev/null); [ -z "$LBS" ] && LBS=512
BS_OK=""; SKIPPED=""
for b in $BS_LIST; do
  if [ $((b % LBS)) -eq 0 ]; then BS_OK="$BS_OK $b"; else SKIPPED="$SKIPPED $b"; fi
done
BS_LIST="$BS_OK"

IOSTAT_INT=1                                       # iostat 采样间隔（秒）
ISAMPLES=$((RUNTIME / IOSTAT_INT - 1)); [ "$ISAMPLES" -lt 1 ] && ISAMPLES=1

NB=0; for x in $BS_LIST; do NB=$((NB+1)); done
NQ=0; for x in $QD_LIST; do NQ=$((NQ+1)); done
TOTAL=$((NB*NQ))

# ==================== 测试前：记录 SMART + PCIe 链路 ====================
ADDR=$(cat "/sys/block/$DEV/device/address" 2>/dev/null)
INFO="$LOG/info_before_${DEV}-${MN}.txt"
{
  echo "=========== 测试前盘信息 ==========="
  echo "记录时间  : $(date '+%F %T')"
  echo "设备      : /dev/$DEV"
  echo "型号(MN)  : $MN"
  echo "序列号(SN): $(cat /sys/block/$DEV/device/serial 2>/dev/null | xargs)"
  echo "固件(FR)  : $(cat /sys/block/$DEV/device/firmware_rev 2>/dev/null | xargs)"
  echo "PCI地址   : $ADDR"
  echo "容量      : $(blockdev --getsize64 /dev/$DEV 2>/dev/null | awk '{printf "%.2fT", $1/1000/1000/1000/1000}')"
  echo "逻辑扇区  : ${LBS}B"
  echo "mdts      : $(nvme id-ctrl /dev/$DEV 2>/dev/null | awk '/^mdts/{print $3}')   max_sectors: $(cat /sys/block/$DEV/queue/max_sectors_kb 2>/dev/null)K"
  echo "挂载      : $(lsblk -nro MOUNTPOINT /dev/$DEV 2>/dev/null | grep -q '[^[:space:]]' && echo 已挂载 || echo 未挂载)"
  echo
  echo "=========== PCIe 链路 (lspci) ==========="
  lspci -vv -s "$ADDR" 2>/dev/null | grep -E "LnkCap:|LnkSta:|LnkCtl:|DevSta:"
  echo
  echo "=========== SMART (before) ==========="
  nvme smart-log /dev/$DEV 2>/dev/null
  echo
  echo "=========== id-ctrl ==========="
  nvme id-ctrl /dev/$DEV 2>/dev/null
} > "$INFO" 2>&1
LNKSTA=$(lspci -vv -s "$ADDR" 2>/dev/null | grep -oE 'LnkSta:.*')
LINKSPD=$(echo "$LNKSTA" | grep -oE 'Speed [0-9.]+GT/s' | awk '{print $2}')
LINKWID=$(echo "$LNKSTA" | grep -oE 'Width x[0-9]+' | awk '{print $2}' | tr -d 'x')
LNKMAX=$(lspci -vv -s "$ADDR" 2>/dev/null | grep -oE 'LnkCap:.*' | grep -oE 'Speed [0-9.]+GT/s' | awk '{print $2}')

echo "盘=/dev/$DEV  型号=$MN  链路=${LINKSPD} x${LINKWID}（最大 ${LNKMAX}）  逻辑扇区=${LBS}B  区间=${SIZE_G}G/用例  起始offset=${OFFSET_G}G  用例=$TOTAL  需占用=$((SIZE_G*TOTAL))G  日志=$LOG"
echo "测试前 SMART / 链路信息已记录: $INFO"
[ -n "$SKIPPED" ] && echo "已跳过（非 ${LBS}B 对齐，O_DIRECT 会 EINVAL）:${SKIPPED}"
echo
# ==================== 预处理 ====================
# 系统盘保护（format 前必查 ✓）
assert_not_sysdisk "$DEV" || { echo "[保护] 系统盘检查未通过，终止 ✗"; exit 1; }

#格式化
echo "========format drive========"
nvme format /dev/$DEV -f
sync
sleep 3
#顺序写预处理
echo "========Seq precondition========"
    fio --ioengine=libaio --direct=1 --thread --norandommap --stonewall \
        --randrepeat=0 --allrandrepeat=0 --group_reporting \
        --filename="/dev/$DEV" --name=${DEV}-${MN}_128k_1_128_seq_init --output="$LOG/${DEV}-${MN}_128k_1_128_seq_init.log" \
        --rw=write --bs=128k --numjobs=1 --iodepth=128 \
        --loops=2 --size=100% --status-interval=180 \
        --log_avg_msec=1000 --bwavgtime=1000 >/dev/null
        
#随机写预处理
echo "========random precondition========"
    fio --ioengine=libaio --direct=1 --thread --norandommap --stonewall \
        --randrepeat=0 --allrandrepeat=0 --group_reporting \
        --filename="/dev/$DEV" --name=${DEV}-${MN}_4k_8_64_random_init --output="$LOG/${DEV}-${MN}_4k_8_64_random_init.log" \
        --rw=randwrite --bs=4k --numjobs=8 --iodepth=64 \
        --time_based --runtime=14400 --status-interval=180 \
        --log_avg_msec=1000 --bwavgtime=1000 >/dev/null

# ==================== 随机读测试 ====================              
g=0; n=0
for bs in $BS_LIST; do
  g=$((g+1))
  echo "===== bs=$bs （第 $g/$NB 组）====="
  for qd in $QD_LIST; do
    n=$((n+1)); OFF=$((OFFSET_G + (n-1)*SIZE_G))
    T="${DEV}-${MN}_off${OFF}G_bs${bs}_qd${qd}"; F="$LOG/${T}.log"
    printf "[%2d/%d] 区间 %4sG~%4sG  bs=%-8s qd=%-4s " "$n" "$TOTAL" "$OFF" "$((OFF+SIZE_G))" "$bs" "$qd"

    BSH_IO=$(awk -v b="$bs" 'BEGIN{if(b>=1024) printf "%dk", b/1024; else printf "%d", b}')
    iostat -xdmt "$IOSTAT_INT" "$ISAMPLES" "/dev/$DEV" > "$LOG/iostat_${DEV}-${MN}_bs${BSH_IO}_qd${qd}_randread.log" 2>&1 &
    fio --ioengine=libaio --direct=1 --thread --norandommap --stonewall \
        --randrepeat=0 --allrandrepeat=0 --group_reporting \
        --filename="/dev/$DEV" --name="$T" --output="$F" \
        --rw=randread --bs="$bs" --numjobs=1 --iodepth="$qd" \
        --time_based --runtime="$RUNTIME" --offset="${OFF}G" --size="${SIZE_G}G" \
        --percentile_list="$PCT_LIST" >/dev/null

    IOPS=$(grep -oE 'IOPS=[0-9.]+[kM]?' "$F" | head -1 | cut -d= -f2)
    BW=$(grep -oE 'BW=[0-9.]+[KMGT]?iB/s' "$F" | head -1 | cut -d= -f2)
    CLAT=$(grep -E '^\s+clat \(' "$F" | grep -oE 'avg= *[0-9.]+' | head -1 | tr -d ' ' | cut -d= -f2)
    U_AVG=$(grep -oE 'clat \((nsec|usec|msec|sec)\)' "$F" | head -1 | grep -oE 'nsec|usec|msec|sec')
    U_PCT=$(grep -oE 'clat percentiles \((nsec|usec|msec|sec)\)' "$F" | head -1 | grep -oE 'nsec|usec|msec|sec')

    L25=$(gp 25.0000 "$F");      L50=$(gp 50.0000 "$F")
    L90=$(gp 90.0000 "$F");      L99=$(gp 99.0000 "$F")
    L999=$(gp 99.9000 "$F");     L9999=$(gp 99.9900 "$F")
    L99999=$(gp 99.9990 "$F");   L999999=$(gp 99.9999 "$F")

    echo "IOPS=${IOPS:-NA}  BW=${BW:-NA}  lat_avg=${CLAT:-NA}${U_AVG:-}  分位点单位=${U_PCT:-NA}  p25=${L25}  p50=${L50}  p90=${L90}  p99=${L99}  p99.9=${L999}  p99.99=${L9999}  p99.999=${L99999}  p99.9999=${L999999}"

    printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" \
      "${OFF}G" "$bs" "$qd" "${IOPS:-NA}" "${BW:-NA}" "${CLAT:-NA}" "${U_AVG:-NA}" "${U_PCT:-NA}" \
      "$L25" "$L50" "$L90" "$L99" "$L999" "$L9999" "$L99999" "$L999999" >> "$R"
  done
  if [ "$g" -lt "$NB" ]; then
    echo "  bs=$bs 组完成，等待执行下一组..."
  fi
  echo
done

# ==================== 测试后：记录 SMART + PCIe 链路 ====================
INFO2="$LOG/info_after_${DEV}-${MN}.txt"
{
  echo "=========== 测试后盘信息 ==========="
  echo "记录时间  : $(date '+%F %T')"
  echo "设备      : /dev/$DEV"
  echo "型号(MN)  : $MN"
  echo "序列号(SN): $(cat /sys/block/$DEV/device/serial 2>/dev/null | xargs)"
  echo "PCI地址   : $ADDR"
  echo
  echo "=========== PCIe 链路 (lspci) ==========="
  lspci -vv -s "$ADDR" 2>/dev/null | grep -E "LnkCap:|LnkSta:|LnkCtl:|DevSta:"
  echo
  echo "=========== SMART (after) ==========="
  nvme smart-log /dev/$DEV 2>/dev/null
  echo
  echo "=========== error-log (after) ==========="
  nvme error-log /dev/$DEV 2>/dev/null
} > "$INFO2" 2>&1

# 测试前后关键项对比
{
  echo
  echo "=========== 测试前后对比 ==========="
  printf "  %-20s %-22s %s\n" "项目" "before" "after"
  for k in percentage_used temperature data_units_read data_units_written media_errors; do
    b=$(grep -m1 "^$k" "$INFO"  2>/dev/null | sed 's/.*: *//')
    a=$(grep -m1 "^$k" "$INFO2" 2>/dev/null | sed 's/.*: *//')
    printf "  %-20s %-22s %s\n" "$k" "${b:-NA}" "${a:-NA}"
  done
} | tee -a "$INFO2"

echo "测试后 SMART / 链路信息已记录: $INFO2"
echo

{
  printf "%-8s %-10s %-5s %-9s %-10s %-9s %-6s %-7s %-7s %-7s %-7s %-7s %-8s %-9s %-10s %-11s\n" \
    offset blocksize qd IOPS BW lat_avg avg_unit pct_unit p25 p50 p90 p99 p99.9 p99.99 p99.999 p99.9999
  awk -F'\t' '{printf "%-8s %-10s %-5s %-9s %-10s %-9s %-6s %-7s %-7s %-7s %-7s %-7s %-8s %-9s %-10s %-11s\n", \
    $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16}' "$R"
} > "$LOG/summary_${DEV}-${MN}.txt"
echo "完成，共 $n 个用例。汇总: $LOG/summary_${DEV}-${MN}.txt"
