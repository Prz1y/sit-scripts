#!/bin/bash
# 只读：取 10-15 十二盘单盘 RAID0 轮 summary 中 256k/1m 顺序行，用于与直通轮对照。
export LC_ALL=C
f=/root/hdd_12raid0_20261015/hdd_fio_20261015_154642/summary_multi.csv
date -Is
echo '=== RAID0 轮 256k/1m 顺序行（每盘） ==='
awk -F, 'NR==1 || ($1=="seqread" && ($2=="256k"||$2=="1m")) || ($1=="seqwrite" && ($2=="256k"||$2=="1m"))' "$f" | head -30
echo '=== RAID0 轮 顺序聚合（按 bs 求 12 盘合计 bw） ==='
awk -F, 'NR>1 && ($1=="seqread"||$1=="seqwrite") {k=$1" "$2; s[k]+=$7; n[k]++} END{for (k in s) printf "%s n=%d sum=%.1f MB/s\n", k, n[k], s[k]}' "$f" | sort
date -Is
echo PROBE_DONE
