#!/bin/bash
# Case 08 快速验证: 1GB/s限速随机写 (rs=4096)
source "$(dirname "$0")/_common.sh"

run_case "08_rand_write_1gbps_rs4096" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/8 --rate=5000/1000m --openchunks=8
