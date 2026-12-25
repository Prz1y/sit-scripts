#!/bin/bash

# 被测盘片盘符
DEV=$1
BDF=$2
SPDK_URL=$3
fio_URL=$4
TIME=900
ramp_time=180

# Input validation
if [ $# -ne 4 ]; then
    echo "Usage: $0 <DEV> <BDF> <SPDK_PATH> <FIO_PATH>"
    echo "Example: $0 nvme0n1 0000:ca:00.0 /home /home"
    exit 1
fi



# Validate device
if [ ! -e "/dev/$DEV" ]; then
    echo "Error: Device /dev/$DEV not found."
    exit 1
fi

# Validate paths
if [ ! -f "${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin" ]; then
    echo "Error: SPDK fio_plugin not found at ${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin"
    exit 1
fi

if [ ! -f "${fio_URL}/fio/fio" ]; then
    echo "Error: FIO binary ${fio_URL}/fio/fio not found."
    exit 1
fi

# 将 BDF 中的 ':' 替换为 '.' 用于 SPDK 解析
BDF=${BDF//:/\.}  # 0000:ca:00.0 → 0000.ca.00.0

# Create output directories
mkdir -p "$DEV"/{"$DEV"_log,"$DEV"_data}

# Save System Information
dmidecode | grep "System Information" -A9 | egrep "Manufacturer|Product|Serial" > ./"$DEV"/"$DEV"_log/server_info.log
lscpu > ./"$DEV"/"$DEV"_log/cpu_info.log
dmidecode -t memory > ./"$DEV"/"$DEV"_log/memory_info.log
uname -a > ./"$DEV"/"$DEV"_log/os_info.log

# Save SSD Information
lspci | grep -i non > ./"$DEV"/"$DEV"_log/lspci_info.log
nvme id-ctrl /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_id_ctrl_info.log
nvme id-ns /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_id_ns_info.log
nvme smart-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_info_before.log
nvme intel smart-log-add /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_add_info_before.log 2>/dev/null || true

# 格式化盘
echo "Formatting /dev/${DEV}..."
nvme format /dev/${DEV} -s 1

# 进入用户态
cd ${SPDK_URL}/spdk/
./scripts/setup.sh
./scripts/setup.sh status
cd -
#设置大页内存
echo "vm.nr_hugepages = 5120" | sudo tee -a /etc/sysctl.conf
sudo sysctl -p
cat /proc/meminfo | grep -i huge

# Precondition: Sequential write
echo "3 loops sequential write precondition"
date
LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
  ${fio_URL}/fio/fio \
  --name=seq_write_precondition \
  --filename="trtype=PCIe traddr=${BDF} ns=1" \
  --ioengine=spdk \
  --direct=1 --thread=1 --norandommap --stonewall \
  --mem_size_mb=2048 \
  --size=100% \
  --rw=write \
  --bs=128k \
  --numjobs=1 \
  --iodepth=128 \
  --loops=3 \
  --log_avg_msec=1000 \
  --bwavgtime=1000 \
  --group_reporting \
  --output="${DEV}/${DEV}_Sequential_WR_precondition.log" \
  --write_lat_log="${DEV}/${DEV}_Sequential_WR_precondition_lat" \
  --write_bw_log="${DEV}/${DEV}_Sequential_WR_precondition_bw" \
  --write_iops_log="${DEV}/${DEV}_Sequential_WR_precondition_iops" \
  --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999

# ==================== Sequential Tests ====================
total_tests=0
failed_tests=0

# Sequential Write
for bs in 1024k 512k 256k 128k 64k 32k 16k 8k 4k; do
    for jobs in 1; do
        for queue_depth in 1 2 4 8 16 32 64 128; do
            job_name="${bs}_Sequential_WR_${jobs}job_${queue_depth}QD"
            echo "[$(date)] Running: $job_name"
            LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                ${fio_URL}/fio/fio \
                --filename="trtype=PCIe traddr=${BDF} ns=1" \
                --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                --mem_size_mb=2048 \
                --stonewall --group_reporting \
                --name=${job_name} \
                --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                --numjobs=${jobs} --iodepth=${queue_depth} \
                --rw=write --bs=${bs} --size=100% \
                --log_avg_msec=1000 --bwavgtime=1000  \
                --output=./${DEV}/${DEV}_data/${job_name}.log
            if [ $? -ne 0 ]; then
                ((failed_tests++))
                echo "ERROR: $job_name failed!" >&2
            fi
            ((total_tests++))
        done
    done
done

# Sequential Read
for bs in 1024k 512k 256k 128k 64k 32k 16k 8k 4k; do
    for jobs in 1; do
        for queue_depth in 1 2 4 8 16 32 64 128; do
            job_name="${bs}_Sequential_RD_${jobs}job_${queue_depth}QD"
            echo "[$(date)] Running: $job_name"
            LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                ${fio_URL}/fio/fio \
                --filename="trtype=PCIe traddr=${BDF} ns=1" \
                --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                --mem_size_mb=2048 \
                --stonewall --group_reporting \
                --name=${job_name} \
                --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                --numjobs=${jobs} --iodepth=${queue_depth} \
                --rw=read --bs=${bs} --size=100% \
                --log_avg_msec=1000 --bwavgtime=1000 \
                --output=./${DEV}/${DEV}_data/${job_name}.log
            if [ $? -ne 0 ]; then
                ((failed_tests++))
                echo "ERROR: $job_name failed!" >&2
            fi
            ((total_tests++))
        done
    done
done

# Sequential Mixed (rw)
for bs in 1024k 512k 256k 128k 64k 32k 16k 8k 4k; do
    for rwmix in 70 50; do
        for jobs in 1; do
            for queue_depth in 1 2 4 8 16 32 64 128; do
                job_name="${bs}_Sequential_mix_${rwmix}_1job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --stonewall --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=rw --rwmixread=${rwmix} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done
done

# ==================== Random Precondition ====================
echo "Random write precondition"
date
LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
  ${fio_URL}/fio/fio \
  --name=rand_write_steady \
  --filename="trtype=PCIe traddr=${BDF} ns=1" \
  --ioengine=spdk --size=100% \
  --direct=1 --thread \
  --mem_size_mb=2048 \
  --rw=randwrite \
  --bs=4k \
  --numjobs=1 \
  --iodepth=128 \
  --runtime=8h \
  --time_based \
  --ramp_time=${ramp_time} \
  --log_avg_msec=1000 \
  --bwavgtime=1000 \
  --group_reporting \
  --output="${DEV}/${DEV}_Random_WR_precondition.log" \
  --write_bw_log="${DEV}/${DEV}_Random_WR_precondition_bw" \
  --write_iops_log="${DEV}/${DEV}_Random_WR_precondition_iops" \
  --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
  --randrepeat=0

# ==================== Random Tests ====================
for bs in 4k 8k 16k 32k 64k 128k 256k 512k 1024k; do

    # randwrite: jobs=4,8; qd=8,16
    for rw in randwrite; do
        for jobs in 4 8; do
            for queue_depth in 8 16; do
                job_name="${bs}_Random_WR_${jobs}job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=${rw} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000  \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

    # randwrite: jobs=1; qd=1..128
    for rw in randwrite; do
        for jobs in 1; do
            for queue_depth in 1 2 4 8 16 32 64 128; do
                job_name="${bs}_Random_WR_${jobs}job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=${rw} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000  \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

    # randread: jobs=1; qd=1..128
    for rw in randread; do
        for jobs in 1; do
            for queue_depth in 1 2 4 8 16 32 64 128; do
                job_name="${bs}_Random_RD_${jobs}job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=${rw} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000 \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

    # randread: jobs=4,8; qd=8,16,32,64
    for rw in randread; do
        for jobs in 4 8; do
            for queue_depth in 8 16 32 64; do
                job_name="${bs}_Random_RD_${jobs}job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=${rw} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000 \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

    # Random Mixed: rwmix=70,17; jobs=1; qd=1..128
    for rwmix in 70 30; do
        for jobs in 1; do
            for queue_depth in 1 2 4 8 16 32 64 128; do
                job_name="${bs}_Random_mix_${rwmix}_${jobs}job_${queue_depth}QD"
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=randrw --rwmixread=${rwmix} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000 \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

    # Random Mixed: rwmix=70,30; jobs=4,8; qd=8,16,32
    for rwmix in 70 30; do
        for jobs in 4 8; do
            for queue_depth in 8 16 32; do
                job_name="${bs}_Random_mix_${rwmix}_${jobs}job_${queue_depth}QD"   
                echo "[$(date)] Running: $job_name"
                LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin \
                    ${fio_URL}/fio/fio \
                    --filename="trtype=PCIe traddr=${BDF} ns=1" \
                    --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 \
                    --mem_size_mb=2048 \
                    --group_reporting \
                    --name=${job_name} \
                    --ramp_time=${ramp_time} --runtime=$TIME --time_based \
                    --numjobs=${jobs} --iodepth=${queue_depth} \
                    --rw=randrw --rwmixread=${rwmix} --bs=${bs} --size=100% \
                    --log_avg_msec=1000 --bwavgtime=1000 \
                    --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 \
                    --output=./${DEV}/${DEV}_data/${job_name}.log
                if [ $? -ne 0 ]; then
                    ((failed_tests++))
                    echo "ERROR: $job_name failed!" >&2
                fi
                ((total_tests++))
            done
        done
    done

done

# ==================== Cleanup ====================
cd ${SPDK_URL}/spdk/
./scripts/setup.sh reset
cd -

# Post-test SMART logs
nvme smart-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_info_after.log
nvme intel smart-log-add /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_add_info_after.log 2>/dev/null || true
nvme error-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_error_log_after.log

# Summary
echo "========================================"
echo "Total tests executed: $total_tests"
echo "Failed tests: $failed_tests"
echo "All logs saved in: ./$DEV/"
echo "Test completed at: $(date)"
echo "========================================"
