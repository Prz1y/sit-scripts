#!/bin/bash
# =============================================================================
# Case 07: 随机写基础性能
# 用法: sudo ./07_rand_write.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 07: 随机写基础性能"
qdList=(1 8)
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)
for qd in "${qdList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        run_case "07_rand_write_qd${qd}_rs${recordsize}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=200 \
            --regionname=region0 --datasize=2g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/${qd} --rate=5000/5000m --openchunks=1
    done
done
