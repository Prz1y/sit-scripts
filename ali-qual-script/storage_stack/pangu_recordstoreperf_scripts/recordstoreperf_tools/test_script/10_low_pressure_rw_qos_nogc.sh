#!/bin/bash
# =============================================================================
# Case 10: 低压力读写QoS (no GC)
# 用法: sudo ./10_low_pressure_rw_qos_nogc.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 10: 低压力读写QoS (no GC)"
run_case "10_low_pressure_rw_qos_nogc" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=900 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/8 \
    --qd=32/8 --openchunks=32 --rate=40/100m
