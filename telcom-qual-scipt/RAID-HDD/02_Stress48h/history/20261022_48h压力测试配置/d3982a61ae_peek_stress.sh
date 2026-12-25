#!/bin/bash
export LC_ALL=C
cd /root/hdd_stress_20261022 || exit 1
date -Is
echo '--- samples ---'; tail -4 monitor/samples.log
echo '--- alerts ---'; tail -3 monitor/alerts.log 2>/dev/null || echo NO_ALERTS
echo '--- state ---'; cat state.txt
echo '--- formal tail ---'; tail -2 formal.log
echo "FIO=$(pgrep -x fio | wc -l)"
date -Is
