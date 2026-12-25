#!/bin/bash
# =============================================================================
# Case 17: Open WL Read Disturb 场景1 (不同 Padding+Runtime)
# 用法: sudo ./17_read_disturb_s1.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 17: Open WL Read Disturb 场景1 (不同Padding+Runtime)"

# No Padding, runtime=2s
run_case "17_read_disturb_s1_no_padding_rt2s" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=2 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1

# PaddingSize=2/5/10/20MB, runtime=2s
paddingSizeList=(2 5 10 20)
for paddingSize in "${paddingSizeList[@]}"; do
    run_case "17_read_disturb_s1_padding${paddingSize}m_rt2s" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=2 \
        --regionname=region0 --datasize=1g --chunksize=40m \
        --recordsize=32768 --iosize=1/1 \
        --qd=32/0 --openchunks=1 \
        --regionname=region1 --datasize=${paddingSize}m --chunksize=1m \
        --recordsize=32768 --iosize=1/1 \
        --qd=0/0 --openchunks=1
done

# PaddingSize=20MB, runtime=10/20/60/120/300/600/900s
runtimeList=(10 20 60 120 300 600 900)
for runtime in "${runtimeList[@]}"; do
    run_case "17_read_disturb_s1_padding20m_rt${runtime}s" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=${runtime} \
        --regionname=region0 --datasize=1g --chunksize=40m \
        --recordsize=32768 --iosize=1/1 \
        --qd=32/0 --openchunks=1 \
        --regionname=region1 --datasize=20m --chunksize=1m \
        --recordsize=32768 --iosize=1/1 \
        --qd=0/0 --openchunks=1
done
