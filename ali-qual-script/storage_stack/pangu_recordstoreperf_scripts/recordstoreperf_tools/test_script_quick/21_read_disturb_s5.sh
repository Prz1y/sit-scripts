#!/bin/bash
# Case 21 快速验证: Open WL Read Disturb 场景5 (padding=10m)
source "$(dirname "$0")/_common.sh"

run_case "21_read_disturb_s5_padding10m" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1 \
    --regionname=region1 --datasize=10m --chunksize=1m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=1
