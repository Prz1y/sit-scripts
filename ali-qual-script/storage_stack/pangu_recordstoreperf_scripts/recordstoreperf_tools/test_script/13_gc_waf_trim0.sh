#!/bin/bash
# =============================================================================
# Case 13: GC 写放大 Disable Trim
# 注意: 此测试耗时极长（每组约 10800 + 12*900s），9*3*6=162 组
# 用法: sudo ./13_gc_waf_trim0.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 13: GC写放大 Disable Trim"
# 水位档由 config 的 GC_WAF_RATIO_LIST × CAPACITY_GB 换算(fill)；无 config 时回退历史绝对值
dataSizeList=($(fill_ratio_list "${GC_WAF_RATIO_LIST:-}"))
if [ "${#dataSizeList[@]}" -eq 0 ]; then
    dataSizeList=(4000 4400 4800 5200 5600 6000 6400 6800 7200)
fi
# openChunkCntList=(128 16 1)
# recordSizeList=(4096 8192 16384 32768 65536 524288)

openChunkCntList=(128 16)
recordSizeList=(4096 16384 32768 65536)

for dataSize in "${dataSizeList[@]}"; do
    for openChunkCnt in "${openChunkCntList[@]}"; do
        for recordSize in "${recordSizeList[@]}"; do
            # Step1: 格盘+短时预热
            run_case "13_gc_waf_trim0_ds${dataSize}g_oc${openChunkCnt}_rs${recordSize}_step1_format" \
                sudo ${PERF_BIN} --enable_ssd_trim=0 --ioengine=pangu2 fio_clean ${DEVICE} \
                --runtime=60 \
                --regionname=region0 --datasize=10g --chunksize=40m \
                --recordsize=${recordSize} --iosize=1/1 \
                --qd=0/8 --openchunks=${openChunkCnt}

            # Step2: 写满水位
            run_case "13_gc_waf_trim0_ds${dataSize}g_oc${openChunkCnt}_rs${recordSize}_step2_fillup" \
                sudo ${PERF_BIN} --enable_ssd_trim=0 --ioengine=pangu2 fio ${DEVICE} \
                --runtime=10800 \
                --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
                --recordsize=${recordSize} --iosize=1/1 \
                --qd=0/8 --openchunks=${openChunkCnt}

            # Step3: 稳态测试 12轮
            # for num in $(seq 1 12); do
            for num in $(seq 1 3); do
                run_case "13_gc_waf_trim0_ds${dataSize}g_oc${openChunkCnt}_rs${recordSize}_step3_round${num}" \
                    sudo ${PERF_BIN} --enable_ssd_trim=0 --warmup=3600 --ioengine=pangu2 fio ${DEVICE} \
                    --runtime=900 \
                    --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
                    --recordsize=${recordSize} --iosize=1/1 \
                    --qd=0/8 --openchunks=${openChunkCnt}
            done
        done
    done
done
