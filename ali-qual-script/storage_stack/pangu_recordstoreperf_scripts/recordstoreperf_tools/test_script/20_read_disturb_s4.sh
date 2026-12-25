#!/bin/bash
# =============================================================================
# Case 20: Open WL Read Disturb 场景4 (warmup 影响)
# 用法: sudo ./20_read_disturb_s4.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 20: Open WL Read Disturb 场景4 (warmup影响)"

# warmup=300s
run_case "20_read_disturb_s4_warmup300s" \
    sudo ${PERF_BIN} --warmup=300 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=120 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1 \
    --regionname=region1 --datasize=20m --chunksize=1m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=1

# warmup=0s
run_case "20_read_disturb_s4_warmup0s" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=120 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1 \
    --regionname=region1 --datasize=20m --chunksize=1m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=1
