#!/bin/bash
# Case 13 快速验证: GC写放大 Disable Trim (ds=20g, oc=1, rs=4096, 3步各10s, 仅1轮)
source "$(dirname "$0")/_common.sh"

# Step1: 格盘
run_case "13_gc_waf_trim0_ds20g_oc1_rs4096_step1_format" \
    sudo ${PERF_BIN} --enable_ssd_trim=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=10g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/8 --openchunks=1

# Step2: 写满水位
run_case "13_gc_waf_trim0_ds20g_oc1_rs4096_step2_fillup" \
    sudo ${PERF_BIN} --enable_ssd_trim=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/8 --openchunks=1

# Step3: 稳态测试 (仅1轮)
run_case "13_gc_waf_trim0_ds20g_oc1_rs4096_step3_round1" \
    sudo ${PERF_BIN} --enable_ssd_trim=0 --warmup=0 --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/8 --openchunks=1
