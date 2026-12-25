#!/bin/bash
# Case 19 快速验证: Open WL Read Disturb 场景3 (rs=16384)
source "$(dirname "$0")/_common.sh"

run_case "19_read_disturb_s3_rs16384" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=16384 --iosize=1/1 \
    --qd=32/0 --openchunks=1
