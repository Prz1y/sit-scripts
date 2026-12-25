#!/bin/bash
# Case 02 快速验证: 随机读 (仅 qd=1, recordsize=4096)
source "$(dirname "$0")/_common.sh"

run_case "02_rand_read_qd1_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --rate=5000/5000m --openchunks=1
