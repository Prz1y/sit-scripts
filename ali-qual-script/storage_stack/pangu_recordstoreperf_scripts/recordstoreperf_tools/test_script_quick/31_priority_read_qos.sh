#!/bin/bash
# Case 31 快速验证: Priority Read打标随机读QoS (rs=4096, qd=1)
source "$(dirname "$0")/_common.sh"

# Step1: 写满
run_case "31_priority_read_qos_rs4096_qd1_step1_fillup" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/0 --openchunks=1 \
    --regionname=region1 --datasize=6000g --chunksize=40m \
    --recordsize=16384 --iosize=1/1 \
    --qd=0/1 --openchunks=128

# Step2: 正式测试
run_case "31_priority_read_qos_rs4096_qd1_step2_run" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/1 --openchunks=128 \
    --regionname=region1 --datasize=6000g --chunksize=40m \
    --recordsize=16384 --iosize=1/1 \
    --qd=1/1 --rate=5000/800m --openchunks=128 \
    --pangu_chunkserver_EnablePriorityRead=true
