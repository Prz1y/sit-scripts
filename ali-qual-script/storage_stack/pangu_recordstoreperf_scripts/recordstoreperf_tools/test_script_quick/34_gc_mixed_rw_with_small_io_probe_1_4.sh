#!/bin/bash
# Case 34 快速验证: 带 GC 读写混合吞吐 + 小 IO 探针 (1:4)
source "$(dirname "$0")/_common.sh"

echo ">>> Case 34 Quick: 带GC读写混合吞吐 + 4K/8K/16K小IO探针 (1:4)"

gcFillGb=300
fgReadGb=100
probeGb=10
probeTotalGb=$((probeGb * 3))
gcWriteGb=$((gcFillGb - fgReadGb - probeTotalGb))
[ "${gcWriteGb}" -gt 0 ] 2>/dev/null || { echo "[FAIL] GC_FILL_GB=${gcFillGb} 过小，需大于 $((fgReadGb + probeTotalGb))"; exit 1; }
ratioName=1_4
rateList=(
    "20 80"
    "80 320"
    "140 560"
    "200 800"
    "260 1040"
    "320 1280"
    "380 1520"
    "400 1600"
)

for ratePair in "${rateList[@]}"; do
    read -r readBw writeBw <<< "${ratePair}"
    run_case "34_gc_mixed_rw_probe_ratio${ratioName}_r${readBw}m_w${writeBw}m" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=90 \
        --regionname=region0 --datasize=${fgReadGb}g --chunksize=40m \
        --recordsize=16384 --iosize=1/1 \
        --qd=16/0 --rate=${readBw}/5000m --openchunks=1 \
        --regionname=region1 --datasize=${gcWriteGb}g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/8 --rate=5000/${writeBw}m --openchunks=8 \
        --regionname=region2 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/1 --rate=4/4m --openchunks=1 \
        --regionname=region3 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=8192 --iosize=1/1 \
        --qd=1/1 --rate=8/8m --openchunks=1 \
        --regionname=region4 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=16384 --iosize=1/1 \
        --qd=1/1 --rate=16/16m --openchunks=1
done
