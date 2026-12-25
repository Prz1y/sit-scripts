#!/bin/bash
# =============================================================================
# Case 16: 带GC背景写随机读延迟稳定性
# 用法: sudo ./16_gc_read_stability.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 16: 带GC背景写随机读延迟稳定性"
ioSizeList=(1 4)
# 水位档由 config 的 STAB_RATIO_LIST × CAPACITY_GB 换算(fill)；无 config 时回退历史绝对值
dataSizeList=($(fill_ratio_list "${STAB_RATIO_LIST:-}"))
if [ "${#dataSizeList[@]}" -eq 0 ]; then
    echo "[WARN] 配置有误，16_gc_read_stability 缺少 dataSizeList!"
    # dataSizeList=(4400 4800 5200 5600 6000 6400 6800)
fi
rateList=(100 200 300 400 500 600 700 800 900 1000 1100 1200)

for dataSize in "${dataSizeList[@]}"; do
    for iosize in "${ioSizeList[@]}"; do
        CASE16_DIR="${LOG_PREFIX}/16_gc_read_stability_ds${dataSize}g_ios${iosize}"
        mkdir -p "${CASE16_DIR}"

        # Step1: Prepare (格盘+预热)
        run_case "16_gc_read_stability_ds${dataSize}g_ios${iosize}_step1_prepare" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=18000 \
            --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
            --recordsize=4096 --iosize=${iosize}/8 \
            --qd=1/8 --openchunks=8

        # Step2: 基线 (无GC写，带 --iostat 采样)
        baseline_label="16_gc_read_stability_ds${dataSize}g_ios${iosize}_baseline"
        run_case "${baseline_label}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
            --runtime=900 \
            --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
            --recordsize=4096 --iosize=${iosize}/8 \
            --qd=1/8 --openchunks=8 \
            --iostat=${CASE16_DIR}/ds${dataSize}g_ios${iosize}_prep.csv
        cp -f "${LOG_PREFIX}/${baseline_label}.log" "${CASE16_DIR}/${baseline_label}.log" 2>/dev/null || true
        cp -f "${LOG_PREFIX}/${baseline_label}.result" "${CASE16_DIR}/${baseline_label}.result" 2>/dev/null || true

        # Step3: 不同GC写带宽
        for rate in "${rateList[@]}"; do
            rate_label="16_gc_read_stability_ds${dataSize}g_ios${iosize}_rate${rate}m"
            run_case "${rate_label}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
                --runtime=900 \
                --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
                --recordsize=4096 --iosize=${iosize}/8 \
                --qd=1/8 --openchunks=8 \
                --rate=5000/${rate}m \
                --iostat=${CASE16_DIR}/ds${dataSize}g_ios${iosize}_${rate}m.csv
            cp -f "${LOG_PREFIX}/${rate_label}.log" "${CASE16_DIR}/${rate_label}.log" 2>/dev/null || true
            cp -f "${LOG_PREFIX}/${rate_label}.result" "${CASE16_DIR}/${rate_label}.result" 2>/dev/null || true
        done

        # Step4: 后处理 - 秒级平均读延迟
        echo "--- 后处理: ds${dataSize}g_ios${iosize} 秒级平均读延迟 ---" \
            > "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_avg_latency.txt"
        colFiles=""
        for rate in "${rateList[@]}"; do
            csvFile="${CASE16_DIR}/ds${dataSize}g_ios${iosize}_${rate}m.csv"
            colFile="${CASE16_DIR}/col_avg_${rate}m"
            if [ -f "${csvFile}" ]; then
                awk '{print $4}' "${csvFile}" > "${colFile}"
                colFiles="${colFiles} ${colFile}"
            fi
        done
        if [ -n "${colFiles}" ]; then
            paste ${colFiles} >> "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_avg_latency.txt"
        fi

        # Step5: 后处理 - 秒级最大读延迟
        echo "--- 后处理: ds${dataSize}g_ios${iosize} 秒级最大读延迟 ---" \
            > "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_max_latency.txt"
        colFiles=""
        for rate in "${rateList[@]}"; do
            csvFile="${CASE16_DIR}/ds${dataSize}g_ios${iosize}_${rate}m.csv"
            colFile="${CASE16_DIR}/col_max_${rate}m"
            if [ -f "${csvFile}" ]; then
                awk '{print $5}' "${csvFile}" > "${colFile}"
                colFiles="${colFiles} ${colFile}"
            fi
        done
        if [ -n "${colFiles}" ]; then
            paste ${colFiles} >> "${CASE16_DIR}/ds${dataSize}g_ios${iosize}_max_latency.txt"
        fi

        echo " [完成] Case16 后处理 ds${dataSize}g_ios${iosize} -> ${CASE16_DIR}"
    done
done
