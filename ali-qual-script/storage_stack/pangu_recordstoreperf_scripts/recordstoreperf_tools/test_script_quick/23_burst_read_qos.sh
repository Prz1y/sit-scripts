#!/bin/bash
# Case 23 快速验证: Burst Read QoS (前台+背景读+背景写 1组)
source "$(dirname "$0")/_common.sh"

run_case "23_burst_read_qos_bgwrite100m_bgreadqd32" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --rate=400k --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=40g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1 \
    --regionname=region2 --datasize=100g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --rate=5000/100m --openchunks=1 \
    --regionname=region3 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --rate=4m --qd=32/0 --openchunks=1 \
    --quotaInterval=100000
