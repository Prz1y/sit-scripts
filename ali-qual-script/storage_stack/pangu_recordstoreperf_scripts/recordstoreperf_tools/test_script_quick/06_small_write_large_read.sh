#!/bin/bash
# Case 06 快速验证: 小写大读 (rs=4096, openchunk=1)
source "$(dirname "$0")/_common.sh"

run_case "06_small_write_large_read_rs4096_openchunk1" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=5g --chunksize=4m \
    --recordsize=4096 --iosize=32/1 \
    --qd=1/1 --openchunks=1 --rate=5000/100m \
    --regionname=region1 --datasize=200g --chunksize=40m \
    --recordsize=4096 --iosize=16/16 --qd=0/0
