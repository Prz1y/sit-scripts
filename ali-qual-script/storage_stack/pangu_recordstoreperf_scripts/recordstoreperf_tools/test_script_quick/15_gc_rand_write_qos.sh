#!/bin/bash
# Case 15 快速验证: 带GC QD1随机写延迟QoS (oc=256, rs=4096, ds缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

# Step1: 热盘 Prepare (quick: ds 缩小为20g)
run_case "15_gc_rand_write_qos_oc256_rs4096_step1_prepare" \
    sudo ${PERF_BIN} --enable_ssd_trim=1 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/1 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --openchunks=256

# Step2: 正式测试
run_case "15_gc_rand_write_qos_oc256_rs4096_step2_run" \
    sudo ${PERF_BIN} --warmup=0 --enable_ssd_trim=1 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/1 --openchunks=1 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/1 --openchunks=256
