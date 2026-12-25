#!/bin/bash
# Case 11 快速验证: 大压力背景读写前台随机读延迟QoS (rs=4096, bgwrite=100m, ds缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

# Step1: Prepare (quick: 各 region 缩小为 20g)
run_case "11_heavy_bg_rw_read_qos_prepare_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=16/16 --qd=32/0 --openchunks=1 \
    --regionname=region2 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=16/16 --qd=0/1 --rate=5000/1000m

# Step2: With BG Write
run_case "11_heavy_bg_rw_read_qos_bgwrite100m_rs4096" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=16/16 --qd=32/0 --openchunks=1 \
    --rate=3000/5000m \
    --regionname=region2 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=16/16 --qd=0/2 --rate=5000/100m
