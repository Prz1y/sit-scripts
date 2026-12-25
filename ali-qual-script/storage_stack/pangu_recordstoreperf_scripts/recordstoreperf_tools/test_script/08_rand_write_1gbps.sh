#!/bin/bash
# =============================================================================
# Case 08: 1GB/s 限速随机写
# 用法: sudo ./08_rand_write_1gbps.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 08: 1GB/s限速随机写"
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)
for recordsize in "${recordSizeList[@]}"; do
    run_case "08_rand_write_1gbps_rs${recordsize}" \
        sudo ${PERF_BIN} --warmup=10 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=2g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --qd=0/8 --rate=5000/1000m --openchunks=8
done
