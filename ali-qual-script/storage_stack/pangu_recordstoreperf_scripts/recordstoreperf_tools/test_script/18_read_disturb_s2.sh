#!/bin/bash
# =============================================================================
# Case 18: Open WL Read Disturb 场景2 (不同 QD)
# 用法: sudo ./18_read_disturb_s2.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 18: Open WL Read Disturb 场景2 (不同QD)"
qdList=(1 2 4 8 16 24 32)
for qd in "${qdList[@]}"; do
    run_case "18_read_disturb_s2_qd${qd}" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=60 \
        --regionname=region0 --datasize=1g --chunksize=40m \
        --recordsize=32768 --iosize=1/1 \
        --qd=${qd}/0 --openchunks=1
done
