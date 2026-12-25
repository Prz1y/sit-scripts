#!/bin/bash
# Case 05 快速验证: 背景写流量下随机读 (qd=1, rs=4096, bgwrite=100m)
source "$(dirname "$0")/_common.sh"

run_case "05_rand_read_bgwrite100m_qd1_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --rate=5000/5000m --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --rate=5000/100m --openchunks=1
