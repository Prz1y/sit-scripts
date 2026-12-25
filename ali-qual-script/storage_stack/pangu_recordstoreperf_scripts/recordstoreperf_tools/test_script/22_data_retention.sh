#!/bin/bash
# =============================================================================
# Case 22: Data Retention 7-14 天介质读性能衰减
# 默认执行 Day0: fillup + Day0 nogc/withgc。
# Day7-Day14 只读复测由 tools/case22_data_retention.sh 传入 CASE22_PHASE=readonly 调用本脚本。
# 用法: sudo ./22_data_retention.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

CASE22_PHASE="${CASE22_PHASE:-day0}"
CASE22_DAY="${CASE22_DAY:-day0}"
CASE22_RUNTIME="${CASE22_RUNTIME:-300}"
CASE22_WARMUP_NOGC="${CASE22_WARMUP_NOGC:-300}"
CASE22_WARMUP_WITHGC="${CASE22_WARMUP_WITHGC:-120}"
CASE22_GC_WRITE_RATE="${CASE22_GC_WRITE_RATE:-100m}"

run_case22_nogc() {
    local label="$1"
    run_case "${label}" \
        sudo ${PERF_BIN} --warmup=${CASE22_WARMUP_NOGC} --ioengine=pangu2 fio ${DEVICE} \
        --runtime=${CASE22_RUNTIME} \
        --regionname=region0 --datasize=${DR_R0_GB:-1000}g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=${DR_R1_GB:-5000}g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/0
}

run_case22_withgc() {
    local label="$1"
    run_case "${label}" \
        sudo ${PERF_BIN} --warmup=${CASE22_WARMUP_WITHGC} --ioengine=pangu2 fio ${DEVICE} \
        --runtime=${CASE22_RUNTIME} \
        --regionname=region0 --datasize=${DR_R0_GB:-1000}g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=${DR_R1_GB:-5000}g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/1 --rate=5000/${CASE22_GC_WRITE_RATE} --openchunks=128
}

if [ "${CASE22_PHASE}" = "readonly" ]; then
    echo ">>> Case 22: Data Retention ${CASE22_DAY} 只读复测"
    echo ">>> 注意: 本模式只执行 fio，不执行 fio_clean/format"
    run_case22_nogc "22_data_retention_${CASE22_DAY}_nogc"
    run_case22_withgc "22_data_retention_${CASE22_DAY}_withgc"
    exit 0
fi

echo ">>> Case 22: Data Retention (Day0测试，Day7-Day14由独立工具脚本只读复测)"

# Step1: 写满数据
run_case "22_data_retention_step1_fillup" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=28800 \
    --regionname=region0 --datasize=${DR_R0_GB:-1000}g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/0 --openchunks=1 \
    --regionname=region1 --datasize=${DR_R1_GB:-5000}g --chunksize=40m \
    --recordsize=65536 --iosize=1/1 \
    --qd=0/1 --openchunks=128

# Step2: Day0 随机读基线 (无GC)
run_case22_nogc "22_data_retention_day0_nogc"

# Step3: Day0 随机读 (带GC)
run_case22_withgc "22_data_retention_day0_withgc"

echo ""
echo "*** Case 22 提示: Day0测试完成，请断电静置盘片。"
echo "*** Day7-Day14每天上电后使用 tools/case22_data_retention.sh --day dayX 进行只读复测。"
echo "*** 测试完成后再次断电静置。"
