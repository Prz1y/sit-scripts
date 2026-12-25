#!/bin/bash
mkdir -p /root/memory_perf_test/tools
cp /tmp/memory_perf_test.sh /root/memory_perf_test/
cp -r /tmp/stream_test /root/memory_perf_test/tools/
cp -r /tmp/mlc_test /root/memory_perf_test/tools/
cp -r /tmp/lmbench_test /root/memory_perf_test/tools/
chmod -R +x /root/memory_perf_test/
echo "copy done"
ls -la /root/memory_perf_test/
echo ""
echo "tools:"
ls /root/memory_perf_test/tools/
