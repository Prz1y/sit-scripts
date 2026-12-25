#!/bin/bash
# Case 12 快速验证: GC写放大 Enable Trim (3步×10s, 1轮, ds缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

# Step1: 格盘
run_case "12_gc_waf_trim1_ds20g_oc128_rs4096_step1_format" \
    sudo ${PERF_BIN} --enable_ssd_trim=1 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=10g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --openchunks=128

# Step2: 写满水位 (quick: ds=20g, 仅验证命令链路)
run_case "12_gc_waf_trim1_ds20g_oc128_rs4096_step2_fillup" \
    sudo ${PERF_BIN} --enable_ssd_trim=1 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --openchunks=128

# Step3: 稳态测试 (仅1轮)
run_case "12_gc_waf_trim1_ds20g_oc128_rs4096_step3_round1" \
    sudo ${PERF_BIN} --enable_ssd_trim=1 --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --openchunks=128
