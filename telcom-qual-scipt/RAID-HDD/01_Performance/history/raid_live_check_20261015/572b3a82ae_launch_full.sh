#!/bin/bash
cd /root/hdd_vd_perf || exit 1
if pgrep -af "[f]io|[h]dd_fio_test.sh"; then echo BLOCKED_ACTIVE_TEST; exit 1; fi
bash -n hdd_fio_test.sh || exit 1
python3 -m py_compile collector_check.py || exit 1
bash hdd_fio_test.sh hdd_fio_vd_176_multi.conf
rc=$?
echo WRAPPER_EXIT_CODE=$rc
ps3cli /c1 /e65 /sall show all > baseline_20261014_1647/pd_after.txt
exit $rc
