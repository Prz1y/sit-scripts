#!/bin/bash
# Case 07 快速验证: 随机写 (qd=1, rs=4096)
source "$(dirname "$0")/_common.sh"

run_case "07_rand_write_qd1_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/1 --rate=5000/5000m --openchunks=1
