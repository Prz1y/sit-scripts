#!/bin/bash
# 只读：补采 48h 结束后的 PD 属性（错误计数）与 SEL（若有工具）。
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
ps3cli /c1 /e65 /sall show all > baseline/pd_final_props.txt 2>&1
echo "PD_PROPS_BYTES=$(stat -c%s baseline/pd_final_props.txt)"
grep -cE 'Media Error Count|Other Error Count|Predictive Failure Count' baseline/pd_final_props.txt | sed 's/^/PD_ERR_LINES=/'
echo '--- 关键计数（每盘 3 项）---'
grep -E 'Drive /c1/e65/s|Media Error Count|Other Error Count|Predictive Failure Count|Drive State' baseline/pd_final_props.txt | head -80
echo '--- SEL 工具 ---'
command -v ipmitool || echo NO_IPMITOOL
if command -v ipmitool >/dev/null 2>&1; then ipmitool sel elist 2>&1 | tail -20; fi
echo '--- 开机时间/负载 ---'
uptime -s
cat /proc/loadavg
date -Is
echo FINAL_CHECK_DONE
