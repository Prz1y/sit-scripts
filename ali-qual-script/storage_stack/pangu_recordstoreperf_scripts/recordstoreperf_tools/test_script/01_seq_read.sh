#!/bin/bash
# =============================================================================
# Case 01: 顺序读基础性能
# 测试目的: 不同 IO Size 下的顺序读延迟和带宽
# 用法: sudo ./01_seq_read.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 01: 顺序读基础性能"
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)
for recordsize in "${recordSizeList[@]}"; do
    run_case "01_seq_read_rs${recordsize}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --qd=1/0 --rate=5000/5000m --openchunks=1 \
        --policy=seq/random
done
