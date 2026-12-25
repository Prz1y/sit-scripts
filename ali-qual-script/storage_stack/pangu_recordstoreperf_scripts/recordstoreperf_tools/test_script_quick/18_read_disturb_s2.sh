#!/bin/bash
# Case 18 快速验证: Open WL Read Disturb 场景2 (qd=8)
source "$(dirname "$0")/_common.sh"

run_case "18_read_disturb_s2_qd8" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=8/0 --openchunks=1
