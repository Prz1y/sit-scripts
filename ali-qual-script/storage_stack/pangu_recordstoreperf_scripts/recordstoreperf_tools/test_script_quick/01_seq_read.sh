#!/bin/bash
# Case 01 快速验证: 顺序读 (仅 recordsize=4096)
source "$(dirname "$0")/_common.sh"

run_case "01_seq_read_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --rate=5000/5000m --openchunks=1 \
    --policy=seq/random
