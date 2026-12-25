#!/bin/bash
# Case 10 快速验证: 低压力读写QoS (no GC)
source "$(dirname "$0")/_common.sh"

run_case "10_low_pressure_rw_qos_nogc" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/8 \
    --qd=32/8 --openchunks=32 --rate=40/100m
