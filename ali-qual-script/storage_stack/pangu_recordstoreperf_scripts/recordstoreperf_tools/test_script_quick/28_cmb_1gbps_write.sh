#!/bin/bash
# Case 28 快速验证: CMB SQ 1GB/s限速写 (rs=4096, CMB off + CMB on)
source "$(dirname "$0")/_common.sh"

# CMB 关闭
run_case "28_cmb_1gbps_write_rs4096_cmb_off" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --rate=5000/1000m --openchunks=8

# CMB 开启
run_case "28_cmb_1gbps_write_rs4096_cmb_on" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --rate=5000/1000m --openchunks=8 \
    --pangu_chunkserver_SqInCmb=true
