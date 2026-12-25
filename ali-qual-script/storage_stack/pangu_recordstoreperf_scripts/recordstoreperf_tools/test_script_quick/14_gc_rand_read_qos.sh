#!/bin/bash
# Case 14 快速验证: 带GC背景写随机读QoS (rs=4096, qd=1, gcbw=100m, ds缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

# Step1: 写满 (quick: 缩小为20g)
run_case "14_gc_rand_read_qos_rs4096_qd1_step1_fillup" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/0 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --openchunks=128

# Step2: No GC 基线
run_case "14_gc_rand_read_qos_rs4096_qd1_step2_nogc" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/0

# Step3: 带GC (100m)
run_case "14_gc_rand_read_qos_rs4096_qd1_gcbw100m" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --rate=5000/100m --openchunks=128
