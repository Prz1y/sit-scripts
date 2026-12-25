#!/bin/bash
# =============================================================================
# Case 21: Open WL Read Disturb 场景5 (不同 Padding 大小, runtime=600s)
# 用法: sudo ./21_read_disturb_s5.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 21: Open WL Read Disturb 场景5 (不同Padding大小, runtime=600s)"

# No Padding
run_case "21_read_disturb_s5_no_padding" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=600 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1

# PaddingSize=2/5/10/20/100MB
paddingSizeList=(2 5 10 20 100)
for paddingSize in "${paddingSizeList[@]}"; do
    run_case "21_read_disturb_s5_padding${paddingSize}m" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=600 \
        --regionname=region0 --datasize=1g --chunksize=40m \
        --recordsize=32768 --iosize=1/1 \
        --qd=32/0 --openchunks=1 \
        --regionname=region1 --datasize=${paddingSize}m --chunksize=1m \
        --recordsize=32768 --iosize=1/1 \
        --qd=0/0 --openchunks=1
done
