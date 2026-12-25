#!/bin/bash

# ==================== 参数检查 ====================
if [ $# -ne 2 ]; then
    echo "Usage: $0 <SPDK_PATH> <FIO_PATH>"
    echo "Example: $0 /root/ussfs_419_kernel /root/ussfs_419_kernel"
    exit 1
fi

SPDK_PATH="$1"
FIO_PATH="$2"

# ==================== 测试配置 ====================
BS="16k"
JOBS=1
IODEPTH=16
RAMP_TIME=180


# 测试时长（秒）
RUNTIME_CASE1=$((12 * 3600))   # 12h
RUNTIME_CASE2=$((12 * 3600))   # 12h
RUNTIME_CASE3=$((6 * 24 * 3600))  # 6day
RUNTIME_CASE4=$((6 * 24 * 3600))  # 6day

TEST_DIR="spdk_stability_test_$(date +%Y%m%d_%H%M)"
mkdir -p "$TEST_DIR"/{logs,raw_data,system_info,waf_data}

# ==================== 工具函数 ====================

# 获取 BDF（可靠方法）
get_bdf() {
    local dev=$1
    local controller_path="/sys/block/$dev/device"
    if [ ! -L "$controller_path" ]; then return 1; fi
    local controller=$(basename "$(readlink "$controller_path")")
    local pci_path="/sys/class/nvme/$controller/device"
    if [ ! -L "$pci_path" ]; then return 1; fi
    readlink "$pci_path" | sed 's/.*\/\([0-9a-f:.]*\)/\1/'
}

# 获取 NAND/HOST 写入量（加 sudo）
capture_waf_bytes() {
    local dev=$1
    local tag=$2
    local out_dir="$TEST_DIR/waf_data"
    
    # 执行 smart-log-add 并保存
    if sudo nvme intel smart-log-add "/dev/$dev" > "$out_dir/${dev}_smart_add_${tag}.log" 2>/dev/null; then
        nand=$(grep -oP 'nand_bytes_written\s*:\s*.*sectors:\s*\K[0-9]+' "$out_dir/${dev}_smart_add_${tag}.log")
        host=$(grep -oP 'host_bytes_written\s*:\s*.*sectors:\s*\K[0-9]+' "$out_dir/${dev}_smart_add_${tag}.log")
    fi

    # 如果 Intel log 失败，回退到标准 SMART（但标准 log 没有 NAND）
    if [ -z "$host" ]; then
        units=$(sudo nvme smart-log "/dev/$dev" 2>/dev/null | grep -oP 'data_units_written\s*:\s*\K[0-9,]+' | tr -d ',')
        if [ -n "$units" ]; then
            host="$units"
        fi
    fi

    # 写入扇区数（不是字节！WAF 用扇区数即可）
    echo "$nand,$host" > "$out_dir/${dev}_bytes_${tag}.txt"
}

# 单盘测试函数（使用 --size=100%）
run_single_disk_test() {
    local DEV=$1
    local BDF=$2
    local SPDK_PATH=$3
    local FIO_PATH=$4
    local TEST_DIR=$5

    # SPDK 17.10 要求点分隔格式（0000:65:00.0 → 0000.65.00.0）
    BDF_SPDK="${BDF//:/.}"

    LOG_DIR="$TEST_DIR/logs"
    DATA_DIR="$TEST_DIR/raw_data/"
    mkdir -p "$LOG_DIR" "$DATA_DIR"

    local FIO_CMD="${FIO_PATH}/fio/fio"

    echo "[$(date)] Starting tests for $DEV (BDF: $BDF)"

    # === Precondition: 全盘顺序写 预热===
    echo "[$(date)] Running precondition for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
      --name=seq_write_precondition \
      --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
      --ioengine=spdk \
      --direct=1 --thread=1 --norandommap --stonewall \
      --size=100% \
      --rw=write \
      --bs=128k \
      --numjobs=1 \
      --iodepth=128 \
      --loops=1 \
      --log_avg_msec=1000 \
      --bwavgtime=1000 \
      --group_reporting \
      --output="${LOG_DIR}/${BDF}_128k_Sequential_WR_precondition.log" \
      --write_lat_log="${LOG_DIR}/${BDF}_128k_Sequential_WR_precondition_lat" \
      --write_bw_log="${LOG_DIR}/${BDF}_128k_Sequential_WR_precondition_bw" \
      --write_iops_log="${LOG_DIR}/${BDF}_128k_Sequential_WR_precondition_iops" \

    # === Precondition: 全盘 16k 随机写 8job×QD64（全盘）预热===
    echo "[$(date)] Running precondition for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
      --name=seq_write_precondition \
      --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
      --ioengine=spdk \
      --direct=1 --thread=1 --norandommap --stonewall \
      --size=100% \
      --rw=randwrite \
      --bs=16k \
      --numjobs=8 \
      --iodepth=64 \
      --loops=2 \
      --randrepeat=0 --allrandrepeat=0 \
      --log_avg_msec=1000 \
      --bwavgtime=1000 \
      --group_reporting \
      --output="${LOG_DIR}/${BDF}_Sequential_WR_precondition.log" \
      --write_lat_log="${LOG_DIR}/${BDF}_16k_Random_WR_precondition_lat" \
      --write_bw_log="${LOG_DIR}/${BDF}_16k_Random_WR_precondition_bw" \
      --write_iops_log="${LOG_DIR}/${BDF}_16k_Random_WR_precondition_iops" \


    # === Case 1: 16kB 随机写 (0.5天) ===
    echo "[$(date)] Running random write test for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
        --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
        --ioengine=spdk --size=100% --thread=1 \
        --randrepeat=0 --allrandrepeat=0 --norandommap \
        --name=randwrite --ramp_time=$RAMP_TIME --runtime=$RUNTIME_CASE2 --time_based \
        --numjobs=$JOBS --iodepth=$IODEPTH --rw=randwrite --bs=$BS \
        --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --status-interval=180 \
        --write_iops_log="$DATA_DIR/${BDF}_16k_Random_WD_1job_16QD_iops" \
        --write_bw_log="$DATA_DIR/${BDF}_16k_Random_WD_1job_16QD_bw" \
        --write_lat_log="$DATA_DIR/${BDF}_16k_Random_WD_1job_16QD_lat" \
        --output="$LOG_DIR/${BDF}_16k_Random_WD_1job_16QD.log"

    # === Case 2: 16kB 随机读 (0.5天) ===
    echo "[$(date)] Running random read test for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
        --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
        --ioengine=spdk --size=100% --thread=1 \
        --randrepeat=0 --allrandrepeat=0 --norandommap \
        --name=randread --ramp_time=$RAMP_TIME --runtime=$RUNTIME_CASE1 --time_based \
        --numjobs=$JOBS --iodepth=$IODEPTH --rw=randread --bs=$BS \
        --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --status-interval=180 \
        --write_iops_log="$DATA_DIR/${BDF}_16k_Random_RD_1job_16QD_iops" \
        --write_bw_log="$DATA_DIR/${BDF}_16k_Random_RD_1job_16QD_bw" \
        --write_lat_log="$DATA_DIR/${BDF}_16k_Random_RD_1job_16QD_lat" \
        --output="$LOG_DIR/${BDF}_16k_Random_RD_1job_16QD.log"


    # === Case 3: 16kB 混合读写 R30:W70 (6天) ===
    echo "[$(date)] Running mixed RW test for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
        --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
        --ioengine=spdk --size=100% --thread=1 \
        --randrepeat=0 --allrandrepeat=0 --norandommap \
        --name=mixrw --ramp_time=$RAMP_TIME --runtime=$RUNTIME_CASE3 --time_based \
        --numjobs=$JOBS --iodepth=$IODEPTH --rw=randrw --rwmixread=30 --bs=$BS \
        --group_reporting --log_avg_msec=1000 --bwavgtime=10000 --status-interval=600 \
        --write_iops_log="$DATA_DIR/${BDF}_16k_Random_mix_30_1job_16QD_iops" \
        --write_bw_log="$DATA_DIR/${BDF}_16k_Random_mix_30_1job_16QD_bw" \
        --write_lat_log="$DATA_DIR/${BDF}_16k_Random_mix_30_1job_16QD_lat" \
        --output="$LOG_DIR/${BDF}_16k_Random_mix_30_1job_16QD.log"

    # ====== 4k预热 ======
    echo "[$(date)] Running precondition for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
      --name=seq_write_precondition \
      --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
      --ioengine=spdk \
      --direct=1 --thread=1 --norandommap --stonewall \
      --size=100% \
      --rw=randwrite \
      --bs=4k \
      --numjobs=8 \
      --iodepth=64 \
      --loops=2 \
      --randrepeat=0 --allrandrepeat=0 \
      --log_avg_msec=1000 \
      --bwavgtime=1000 \
      --group_reporting \
      --output="${LOG_DIR}/${BDF}_Sequential_WR_precondition.log" \
      --write_lat_log="${LOG_DIR}/${BDF}_4k_Random_WR_precondition_lat" \
      --write_bw_log="${LOG_DIR}/${BDF}_4k_Random_WR_precondition_bw" \
      --write_iops_log="${LOG_DIR}/${BDF}_4k_Random_WR_precondition_iops" \


    # === Case 4: 4kB 混合读写 R30:W70 (6天) ===
    echo "[$(date)] Running mixed RW test for $DEV"
    LD_PRELOAD="${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" \
    $FIO_CMD \
        --filename="trtype=PCIe traddr=${BDF_SPDK} ns=1" \
        --ioengine=spdk --size=100% --thread=1 \
        --randrepeat=0 --allrandrepeat=0 --norandommap \
        --name=mixrw --ramp_time=$RAMP_TIME --runtime=$RUNTIME_CASE4 --time_based \
        --numjobs=$JOBS --iodepth=$IODEPTH --rw=randrw --rwmixread=30 --bs=4k \
        --group_reporting --log_avg_msec=1000 --bwavgtime=10000 --status-interval=600 \
        --write_iops_log="$DATA_DIR/${BDF}_4k_Random_mix_30_1job_16QD_iops" \
        --write_bw_log="$DATA_DIR/${BDF}_4k_Random_mix_30_1job_16QD_bw" \
        --write_lat_log="$DATA_DIR/${BDF}_4k_Random_mix_30_1job_16QD_lat" \
        --output="$LOG_DIR/${BDF}_4k_Random_mix_30_1job_16QD.log"

    echo "[$(date)] Completed all tests for $DEV"
}

# ==================== 主流程 ====================

# 1. 环境检查
if [ ! -f "${SPDK_PATH}/spdk/examples/nvme/fio_plugin/fio_plugin" ]; then
    echo "ERROR: SPDK fio_plugin not found"
    exit 1
fi
if [ ! -f "${FIO_PATH}/fio/fio" ]; then
    echo "ERROR: FIO binary not found"
    exit 1
fi

# 2. 发现 NVMe 盘（支持 nvme0n1 到 nvme999n1）
DEVS=()
while IFS= read -r dev; do
    [ -n "$dev" ] && DEVS+=("$dev")
done < <(ls /dev/nvme*n1 2>/dev/null | xargs -n1 basename | sort -V)

if [ ${#DEVS[@]} -eq 0 ]; then
    echo "No NVMe disks found!"
    exit 1
fi

echo "Found ${#DEVS[@]} NVMe disks: ${DEVS[*]}"

# 3. 保存系统信息
sudo dmidecode | grep "System Information" -A9 | egrep "Manufacturer|Product|Serial" > "$TEST_DIR/system_info/server_info.log"
lscpu > "$TEST_DIR/system_info/cpu_info.log"
sudo dmidecode -t memory > "$TEST_DIR/system_info/memory_info.log"
uname -a > "$TEST_DIR/system_info/os_info.log"
lspci | grep -i non-volatile > "$TEST_DIR/system_info/lspci_info.log"

# 4. 在 setup.sh 前保存初始 SMART 和 WAF
for dev in "${DEVS[@]}"; do
    sudo nvme id-ctrl "/dev/$dev" > "$TEST_DIR/system_info/${dev}_id_ctrl.log"
    sudo nvme id-ns "/dev/$dev" > "$TEST_DIR/system_info/${dev}_id_ns.log"
    sudo nvme smart-log "/dev/$dev" > "$TEST_DIR/system_info/${dev}_smart_before.log"
    sudo nvme intel smart-log-add "/dev/$dev" > "$TEST_DIR/system_info/${dev}_smart_add_before.log" 2>/dev/null
    capture_waf_bytes "$dev" "before_$dev"
done

# 5. 获取 BDF 并格式化（设备仍在内核中）
DEVS_LIST=()
BDFS_LIST=()
for dev in "${DEVS[@]}"; do
    bdf=$(get_bdf "$dev")
    if [ -z "$bdf" ]; then
        echo "ERROR: Failed to get BDF for $dev"
        exit 1
    fi
    DEVS_LIST+=("$dev")
    BDFS_LIST+=("$bdf")
    echo "Formatting $dev..."
    sudo nvme format "/dev/$dev" -s 1
done

# 6. 绑定到 SPDK（关键！）
cd "${SPDK_PATH}/spdk" || exit 1
echo "Binding NVMe devices to user space..."
sudo ./scripts/setup.sh
sudo ./scripts/setup.sh status
echo "vm.nr_hugepages = 5120" | sudo tee -a /etc/sysctl.conf
sudo sysctl -p
cat /proc/meminfo | grep -i huge
cd - || exit 1
sleep 3

# 7. 并行启动测试（使用 --size=100%）
PIDS=()
for i in "${!DEVS_LIST[@]}"; do
    dev="${DEVS_LIST[i]}"
    bdf="${BDFS_LIST[i]}"
    echo "Starting test for $dev (BDF: $bdf)..."
    run_single_disk_test "$dev" "$bdf" "$SPDK_PATH" "$FIO_PATH" "$TEST_DIR" > "$TEST_DIR/logs/${dev}_full.log" 2>&1 &
    PIDS+=($!)
done

# 8. 等待完成
echo "Waiting for all ${#PIDS[@]} disks to complete..."
wait "${PIDS[@]}"

# 9. 释放设备回内核
cd "${SPDK_PATH}/spdk" || exit 1
echo "Releasing devices back to kernel..."
sudo ./scripts/setup.sh reset
cd - || exit 1
sleep 3

# 10. 采集最终日志
for dev in "${DEVS[@]}"; do
    sudo nvme smart-log "/dev/$dev" > "$TEST_DIR/system_info/${dev}_smart_after.log"
    sudo nvme intel smart-log-add "/dev/$dev" > "$TEST_DIR/system_info/${dev}_smart_add_after.log" 2>/dev/null
    sudo nvme error-log "/dev/$dev" > "$TEST_DIR/system_info/${dev}_error_log_after.log"
    capture_waf_bytes "$dev" "after_$dev"
done

# 11. 计算 WAF
waf_csv="$TEST_DIR/waf_summary.csv"
echo "Disk,Host_Bytes_Written,NAND_Bytes_Written,WAF" > "$waf_csv"
for dev in "${DEVS[@]}"; do
    before="$TEST_DIR/waf_data/${dev}_bytes_before_${dev}.txt"
    after="$TEST_DIR/waf_data/${dev}_bytes_after_${dev}.txt"
    if [ ! -f "$before" ] || [ ! -f "$after" ]; then
        echo "$dev,N/A,N/A,N/A (log missing)" >> "$waf_csv"
        continue
    fi
    IFS=',' read -r nand_b host_b < "$before"
    IFS=',' read -r nand_a host_a < "$after"
    if [[ "$host_a" =~ ^[0-9]+$ ]] && [[ "$host_b" =~ ^[0-9]+$ ]] && [ "$host_a" -gt "$host_b" ]; then
        delta_host=$((host_a - host_b))
        if [[ "$nand_a" =~ ^[0-9]+$ ]] && [[ "$nand_b" =~ ^[0-9]+$ ]]; then
            delta_nand=$((nand_a - nand_b))
            waf=$(awk "BEGIN {printf \"%.4f\", $delta_nand / $delta_host}")
            echo "$dev,$delta_host,$delta_nand,$waf" >> "$waf_csv"
        else
            echo "$dev,$delta_host,N/A,N/A (nand not available)" >> "$waf_csv"
        fi
    else
        echo "$dev,N/A,N/A,N/A (no valid host writes)" >> "$waf_csv"
    fi
done

echo "==============================================="
echo " ALL TESTS COMPLETED!"
echo " Test directory: $TEST_DIR"
echo " Raw data for plotting: $TEST_DIR/raw_data/"
echo " WAF summary: $TEST_DIR/waf_summary.csv"
echo "==============================================="

echo "===================图表生成====================="
mkdir -p "$TEST_DIR"/raw_data/{Random_mix,Random_RD,Random_WD}
mkdir -p "$TEST_DIR"/raw_data/Random_mix/{4k,16k}
# 移动文件
mv $TEST_DIR/raw_data/*Random_mix*  $TEST_DIR/raw_data/Random_mix
mv $TEST_DIR/raw_data/*Random_RD*   $TEST_DIR/raw_data/Random_RD
mv $TEST_DIR/raw_data/*Random_WD*  $TEST_DIR/raw_data/Random_WD
mv $TEST_DIR/raw_data/Random_mix/*4k*  $TEST_DIR/raw_data/Random_mix/4k
mv $TEST_DIR/raw_data/Random_mix/*16k*  $TEST_DIR/raw_data/Random_mix/16k
# 使用子 shell 避免 cd 影响主脚本工作目录
(
    cd "$TEST_DIR/raw_data/Random_mix/4k" && fio_generate_plots 4k_Random_mix
)
(
    cd "$TEST_DIR/raw_data/Random_mix/16k" && fio_generate_plots 16k_Random_mix
)
(
    cd "$TEST_DIR/raw_data/Random_RD" && fio_generate_plots Random_RD
)
(
    cd "$TEST_DIR/raw_data/Random_WD" && fio_generate_plots Random_WD
)

date