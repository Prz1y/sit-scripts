#!/bin/bash
# =============================================================================
# Case 09: 8K Overlap 写放大
# 用法: sudo ./09_overlap_write_amp.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 09: 8K Overlap写放大"
openChunkCntList=(256 128 64 32 16 8 4 2 1)
for openChunkCnt in "${openChunkCntList[@]}"; do
    run_case "09_overlap_write_amp_openchunk${openChunkCnt}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=100g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=0/1 --openchunks=${openChunkCnt}
done
