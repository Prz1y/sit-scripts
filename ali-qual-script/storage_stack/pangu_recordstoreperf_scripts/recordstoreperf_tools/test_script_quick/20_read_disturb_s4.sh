#!/bin/bash
# Case 20 快速验证: Open WL Read Disturb 场景4 (warmup=0, padding=20m)
source "$(dirname "$0")/_common.sh"

run_case "20_read_disturb_s4_warmup0s" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1 \
    --regionname=region1 --datasize=20m --chunksize=1m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=1
