#!/bin/bash
# Case 09 快速验证: 8K Overlap写放大 (openchunk=8)
source "$(dirname "$0")/_common.sh"

run_case "09_overlap_write_amp_openchunk8" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=100g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/1 --openchunks=8
