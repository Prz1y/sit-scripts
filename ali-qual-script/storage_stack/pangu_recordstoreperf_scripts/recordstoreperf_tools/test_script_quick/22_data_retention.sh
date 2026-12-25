#!/bin/bash
# Case 22 快速验证: Data Retention (fillup+Day0 nogc+Day0 withgc 各10s)
source "$(dirname "$0")/_common.sh"

# Step1: 写满数据
run_case "22_data_retention_step1_fillup" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/0 --openchunks=1 \
    --regionname=region1 --datasize=5000g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --openchunks=128

# Step2: Day0 随机读基线 (无GC)
run_case "22_data_retention_day0_nogc" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=5000g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/0

# Step3: Day0 随机读 (带GC)
run_case "22_data_retention_day0_withgc" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=5000g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --rate=5000/100m --openchunks=128
