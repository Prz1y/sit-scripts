#!/bin/bash
# stall_collect_20261014.sh —— 只读取证脚本（P7A40 机器A，槽位 02/42/82/c1）
# 事件1: 2026-10-14 00:11:54~00:16:37 CST，combo 05_rand_read_bgwrite1600m_qd8_rs16384（max 1.125s）
# 事件2: 2026-09-08 开机段内的周期性 ~0.86s 冻结（每10~14s一次；若该开机段 journal 还在则顺带采集）
# 安全性: 全程只读。不执行任何 nvme 命令、不改任何驱动绑定、不写被测盘与 results 目录；
#         仅在输出目录（默认 /tmp 下，系统盘）写文本与一个 tar 包。
# 用法:   sudo bash stall_collect_20261014.sh [输出目录]
#         SKIP_PCIE=1 sudo bash stall_collect_20261014.sh   # 跳过 lspci 读 config space

set -u
OUT="${1:-/tmp/stall_collect_$(date +%Y%m%d_%H%M%S)}"
W1="2026-10-14 00:10:00"; W2="2026-10-14 00:20:00"
mkdir -p "$OUT" || exit 1
log(){ echo "[$(date '+%F %T')] $*"; }

log "输出目录: $OUT"
if [ "$(id -u)" -ne 0 ]; then log "警告: 非 root，dmesg/journalctl/lspci 内容可能不全"; fi

# 00 基本信息
{
  date; uptime; hostname; uname -a; echo "-- /proc/cmdline"; cat /proc/cmdline
  echo "-- timedatectl"; timedatectl 2>&1
  echo "-- THP enabled/defrag"
  cat /sys/kernel/mm/transparent_hugepage/enabled 2>&1
  cat /sys/kernel/mm/transparent_hugepage/defrag 2>&1
  echo "-- hugepages free per node"
  grep -H '' /sys/devices/system/node/node*/hugepages/hugepages-2048kB/free_hugepages 2>&1
  echo "-- 内核可见 nvme 节点（只读 sysfs，非 nvme 命令）"
  ls -l /dev/nvme* 2>&1
  cat /sys/class/nvme/*/address 2>&1
  echo "-- PSI"
  for p in cpu io memory; do echo "[$p]"; cat /proc/pressure/$p 2>&1; done
} > "$OUT/00_basic.txt" 2>&1

# 01 开机段清单
journalctl --list-boots --no-pager > "$OUT/01_journal_boots.txt" 2>&1

# 02-04 事件1窗口的 journal
journalctl -k --since "$W1" --until "$W2" --no-pager > "$OUT/02_kernel_window_1014.txt" 2>&1
journalctl    --since "$W1" --until "$W2" --no-pager -p 3 > "$OUT/03_all_window_errplus_1014.txt" 2>&1
journalctl    --since "$W1" --until "$W2" --no-pager > "$OUT/04_all_window_1014.txt" 2>&1

# 05-06 dmesg 全量 + 关键词
dmesg -T > "$OUT/05_dmesg_full.txt" 2>&1 || dmesg > "$OUT/05_dmesg_full.txt" 2>&1
grep -iE 'aer|mce|nmi|hung|blocked for more than|reset|timeout' "$OUT/05_dmesg_full.txt" 2>/dev/null | tail -500 > "$OUT/06_dmesg_grep.txt"

# 07-10 sysstat 历史采样（sa13/sa14=10月上下文；sa15~sa19 若还是9月的数据会一并带出，文件头可自证日期）
ls -l /var/log/sa > "$OUT/07_sa_ls.txt" 2>&1
for f in /var/log/sa/sa13 /var/log/sa/sa14 /var/log/sa/sa15 /var/log/sa/sa16 /var/log/sa/sa17 /var/log/sa/sa18 /var/log/sa/sa19; do
  [ -r "$f" ] || continue
  b=$(basename "$f")
  sar -f "$f" 2>&1 | head -3 > "$OUT/08_sa_head_$b.txt"
  sar -u -f "$f" > "$OUT/09_sar_u_$b.txt" 2>&1
  sar -q -f "$f" > "$OUT/10_sar_q_$b.txt" 2>&1
done

# 11 rsyslog 落盘那份
zgrep -ihE 'aer|mce|nmi|nvme.*(reset|timeout)|pcieport' /var/log/messages* 2>/dev/null | tail -300 > "$OUT/11_messages_grep.txt"

# 12-15 当前主机状态快照（识别周期性 agent 用）
ps auxww --sort=-%cpu 2>/dev/null | head -25 > "$OUT/12_ps_top.txt"
systemctl list-units --type=service --state=running --no-pager > "$OUT/13_services.txt" 2>&1
last -n 20 > "$OUT/14_last_logins.txt" 2>&1
cat /proc/interrupts > "$OUT/15_interrupts_snapshot.txt" 2>&1

# 17 被测盘 PCIe 状态（lspci 读 config space，不下发 NVMe 命令；SKIP_PCIE=1 跳过）
if [ "${SKIP_PCIE:-0}" != "1" ]; then
  for b in 0000:02:00.0 0000:42:00.0 0000:82:00.0 0000:c1:00.0; do
    d="/sys/bus/pci/devices/$b"
    [ -d "$d" ] || continue
    {
      echo "== $b  driver=$(cat "$d/current_driver" 2>/dev/null || echo none)  numa=$(cat "$d/numa_node" 2>/dev/null)"
      lspci -vvv -s "$b" 2>&1 | grep -E 'SERR|DevCtl|DevSta|LnkSta|LnkCtl|AERCap|CESta|UESta|CEMsk|UESvrt'
    } >> "$OUT/17_pcie_state.txt"
  done
else
  echo "SKIP_PCIE=1, 未采集" > "$OUT/17_pcie_state.txt"
fi

# 20 事件2: 若 2026-09-08 开机段还在 journal 里，顺带采集两段窗口
SEP_BOOT=$(awk '/2026-09-08/{print $1; exit}' "$OUT/01_journal_boots.txt" 2>/dev/null)
if [ -n "${SEP_BOOT:-}" ]; then
  log "发现 2026-09-08 开机段($SEP_BOOT)，采集 9/9 串行run 与 9/11 并行run 窗口"
  journalctl -b "$SEP_BOOT" -k --since "2026-09-09 16:40" --until "2026-09-09 18:10" --no-pager > "$OUT/20_kernel_0909_serial.txt" 2>&1
  journalctl -b "$SEP_BOOT" -k --since "2026-09-11 03:30" --until "2026-09-11 05:30" --no-pager > "$OUT/21_kernel_0911_parallel.txt" 2>&1
else
  echo "list-boots 中无 2026-09-08 开机段，9月 journal 不可查" > "$OUT/20_kernel_0909_serial.txt"
fi

# 30 说明与打包
cat > "$OUT/README.txt" <<EOF
事件1窗口: 2026-10-14 00:11:54~00:16:37 (combo 05_rand_read_bgwrite1600m_qd8_rs16384)
事件2窗口: 2026-09-08 开机段内周期性 ~0.86s 主机级冻结（每10~14s一次，仅在 9/8~9/19 出现过）
未采集: nvme error-log / smart-log —— 被测盘处于 uio 用户态驱动下，本脚本不执行任何 nvme 命令；
        如需补采，请等测试编排全部结束、盘绑定回内核 nvme 后另行进行。
本脚本全程只读，仅写入本目录与同目录下的 tar 包。
EOF
tar czf "${OUT}.tar.gz" -C "$(dirname "$OUT")" "$(basename "$OUT")" 2>&1
log "完成: ${OUT}.tar.gz"
ls -l "${OUT}.tar.gz"
