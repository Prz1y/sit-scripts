#!/bin/bash
# Case 03 快速验证: 背景随机读下顺序读 (前台4048B, bgQd=1)
source "$(dirname "$0")/_common.sh"

run_case "03_seq_read_with_bg_randread_rs4048_bgqd1" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4048 --iosize=1/1 \
    --qd=1/0 --rate=5000/5000m --openchunks=1 --policy=seq/random \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4048 --iosize=1/1 \
    --qd=1/0 --openchunks=1
