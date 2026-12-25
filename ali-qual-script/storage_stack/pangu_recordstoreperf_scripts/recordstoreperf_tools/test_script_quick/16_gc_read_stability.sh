#!/bin/bash
# Case 16 快速验证: 带GC背景写随机读延迟稳定性 (ds缩小为20g便于命令验证, iosize=1, rate=100m)
source "$(dirname "$0")/_common.sh"

dataSize=20
iosize=1
CASE16_DIR="${LOG_PREFIX}/16_gc_read_stability_ds${dataSize}g_ios${iosize}"
mkdir -p "${CASE16_DIR}"

# Step1: Prepare
run_case "16_gc_read_stability_ds${dataSize}g_ios${iosize}_step1_prepare" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
    --recordsize=4096 --iosize=${iosize}/8 \
    --qd=1/8 --openchunks=8

# Step2: 基线 (无GC写，带 --iostat)
rate=100
baseline_label="16_gc_read_stability_ds${dataSize}g_ios${iosize}_baseline"
run_case "${baseline_label}" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
    --recordsize=4096 --iosize=${iosize}/8 \
    --qd=1/8 --openchunks=8 \
    --iostat=${CASE16_DIR}/ds${dataSize}g_ios${iosize}_prep.csv
cp -f "${LOG_PREFIX}/${baseline_label}.log" "${CASE16_DIR}/${baseline_label}.log" 2>/dev/null || true
cp -f "${LOG_PREFIX}/${baseline_label}.result" "${CASE16_DIR}/${baseline_label}.result" 2>/dev/null || true

# Step3: 1个GC写带宽
rate_label="16_gc_read_stability_ds${dataSize}g_ios${iosize}_rate${rate}m"
run_case "${rate_label}" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
    --recordsize=4096 --iosize=${iosize}/8 \
    --qd=1/8 --openchunks=8 \
    --rate=5000/${rate}m \
    --iostat=${CASE16_DIR}/ds${dataSize}g_ios${iosize}_${rate}m.csv
cp -f "${LOG_PREFIX}/${rate_label}.log" "${CASE16_DIR}/${rate_label}.log" 2>/dev/null || true
cp -f "${LOG_PREFIX}/${rate_label}.result" "${CASE16_DIR}/${rate_label}.result" 2>/dev/null || true

# Step4: 后处理验证
echo "--- 后处理: ds${dataSize}g_ios${iosize} 秒级平均读延迟 ---" \
    > "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_avg_latency.txt"
csvFile="${CASE16_DIR}/ds${dataSize}g_ios${iosize}_${rate}m.csv"
if [ -f "${csvFile}" ]; then
    awk '{print $4}' "${csvFile}" >> "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_avg_latency.txt"
fi

echo " [完成] Case16 后处理 ds${dataSize}g_ios${iosize} -> ${CASE16_DIR}"
