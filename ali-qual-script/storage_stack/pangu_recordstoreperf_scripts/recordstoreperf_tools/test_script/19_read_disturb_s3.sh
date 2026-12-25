#!/bin/bash
# =============================================================================
# Case 19: Open WL Read Disturb 场景3 (不同 IO Size)
# 用法: sudo ./19_read_disturb_s3.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 19: Open WL Read Disturb 场景3 (不同IO Size)"
recordSizeList=(4096 8192 16384 32768)
for recordSize in "${recordSizeList[@]}"; do
    run_case "19_read_disturb_s3_rs${recordSize}" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=60 \
        --regionname=region0 --datasize=1g --chunksize=40m \
        --recordsize=${recordSize} --iosize=1/1 \
        --qd=32/0 --openchunks=1
done
