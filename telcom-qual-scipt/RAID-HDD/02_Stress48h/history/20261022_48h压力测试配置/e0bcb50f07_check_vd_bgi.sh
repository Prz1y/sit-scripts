#!/bin/bash
# 只读+一项配置：确认 4 个 VD 无后台初始化，并按需关闭自动 BGI。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
echo '=== 当前 VD 活动操作 ==='
ps3cli /c1 /vall show all 2>&1 | grep -E '^\s*\|[0-9]+/[0-9]+|Active Operations' 
echo '=== 关闭自动 BGI ==='
ps3cli /c1 /vall set autobgi=off 2>&1 | head -8
echo '=== 关闭后回读 ==='
ps3cli /c1 /vall show all 2>&1 | grep -E '^\s*\|[0-9]+/[0-9]+|Active Operations'
date -Is
echo CHECK_DONE
