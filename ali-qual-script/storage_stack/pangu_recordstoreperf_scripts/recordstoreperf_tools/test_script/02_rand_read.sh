#!/bin/bash
# =============================================================================
# Case 02: 随机读基础性能
# 用法: sudo ./02_rand_read.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 02: 随机读基础性能"
qdList=(1 4 8 16 32 64)
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)
for qd in "${qdList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        run_case "02_rand_read_qd${qd}_rs${recordsize}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=200 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=${qd}/0 --rate=5000/5000m --openchunks=1
    done
done
