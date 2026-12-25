#!/bin/bash
# =============================================================================
# Case 04: 背景随机读流量下的顺序读 (前台 16KB)
# 用法: sudo ./04_seq_read_with_bg_randread_rs16k.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 04: 背景随机读下顺序读 (前台16KB)"
bgQdList=(0 1 4)
for bgQd in "${bgQdList[@]}"; do
    bgOpenchunks=1
    if [ ${bgQd} -eq 4 ]; then bgOpenchunks=4; fi
    run_case "04_seq_read_with_bg_randread_rs16k_bgqd${bgQd}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=16384 --iosize=1/1 \
        --qd=1/0 --rate=5000/5000m --openchunks=1 --policy=seq/random \
        --regionname=region1 --datasize=20g --chunksize=40m \
        --recordsize=4048 --iosize=1/1 \
        --qd=${bgQd}/0 --openchunks=${bgOpenchunks}
done
