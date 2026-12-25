#!/bin/bash
# Case 30 快速验证: E2E CRC随机读QoS (rs=4096, qd=1)
source "$(dirname "$0")/_common.sh"

echo "*** 注意: 请确认已format到4096+16 LBA format ***"

# Step1: 写满
run_case "30_e2ecrc_rand_read_qos_rs4096_qd1_step1_fillup" \
    sudo ${PERF_BIN} --e2ecrc=1 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/0 --openchunks=1 \
    --regionname=region1 --datasize=6000g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --openchunks=128

# Step2: 正式测试
run_case "30_e2ecrc_rand_read_qos_rs4096_qd1_step2_run" \
    sudo ${PERF_BIN} --warmup=0 --e2ecrc=1 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/1 --openchunks=128 \
    --regionname=region1 --datasize=6000g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --rate=5000/800m --openchunks=128
