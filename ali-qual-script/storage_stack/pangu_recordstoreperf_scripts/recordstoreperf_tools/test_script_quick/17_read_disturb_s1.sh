#!/bin/bash
# Case 17 快速验证: Open WL Read Disturb 场景1 (padding=20m, runtime=2s)
source "$(dirname "$0")/_common.sh"

run_case "17_read_disturb_s1_padding20m_rt2s" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=2 \
    --regionname=region0 --datasize=1g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=32/0 --openchunks=1 \
    --regionname=region1 --datasize=20m --chunksize=1m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=1
