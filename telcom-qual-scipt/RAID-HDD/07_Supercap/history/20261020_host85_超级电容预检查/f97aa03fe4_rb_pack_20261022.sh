#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
echo '=== final drive states ==='
ps3cli /c1 /e65 /sall show 2>/dev/null | grep -E '^[[:space:]]*\|65:'
echo '=== pack evidence ==='
tar -C /root -czf /root/raid10i_supercap_20261020/rb_io_20261022_evidence.tar.gz rb_io_20261022
ls -la /root/raid10i_supercap_20261020/rb_io_20261022_evidence.tar.gz
echo TEARDOWN_DONE
