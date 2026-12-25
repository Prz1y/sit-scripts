#!/bin/bash
# FIO 单盘时延遍历测试脚本（支持单盘/全盘切换）
#
# 使用说明:
#   1. 需以 root 权限运行本脚本。
#   2. 需提前安装 fio 工具（如: apt install fio 或 yum install fio）。
#   3. 可通过 SYS_DISK_MANUAL 变量手动指定系统盘（如 /dev/sda），否则自动检测。
#   4. 测试结果和日志检查结果将保存在 ./fio_results 目录下。
#   5. 通过参数 --mode=single 或 --mode=all 切换单盘/全盘测试
#
# 可自定义以下测试参数（在脚本顶部修改）:
#   NUMJOBS   - 并行测试线程数（默认: 1）
#   IODEPTH   - IO 队列深度（默认: 1）
#   RUNTIME   - 每项测试运行时间（秒，默认: 60）
#   SIZE      - 每项测试数据量（默认: 10G）
#
# 用法:
#   sudo bash disktest.sh --mode=single   # 只测一块盘
#   sudo bash disktest.sh --mode=all      # 测试所有非系统盘（默认）

# 手动指定系统盘分区（如 /dev/sda），留空则自动检测
SYS_DISK_MANUAL=""

# 测试模式，默认 all（全盘），可选 single（单盘）
MODE="all"

# 解析参数
for arg in "$@"; do
    case $arg in
        --mode=single)
            MODE="single"
            ;;
        --mode=all)
            MODE="all"
            ;;
    esac
done
# 检查 fio 是否允许写入挂载分区（用于辅助跳过系统盘）
FIO_WRITE_MOUNTED=$(fio --help 2>&1 | grep -i "do not use on mounted filesystems")
if [ -n "$FIO_WRITE_MOUNTED" ]; then
    echo "fio 默认不允许对已挂载分区进行写操作，可辅助跳过系统盘。"
fi

# 自动获取所有可用硬盘设备，跳过系统盘
get_non_system_disks() {
    local sys_disk
    if [ -n "$SYS_DISK_MANUAL" ]; then
        sys_disk="$SYS_DISK_MANUAL"
        echo "使用手动指定的系统盘: $sys_disk"
    else
        root_dev=$(df / | tail -1 | awk '{print $1}')
        if [[ "$root_dev" == /dev/* ]]; then
            sys_disk=$(lsblk -no PKNAME "$root_dev" 2>/dev/null)
        else
            sys_disk=$(lsblk -no PKNAME $(lsblk -no NAME,MOUNTPOINT | awk '$2=="/"{print "/dev/"$1}') 2>/dev/null)
        fi
        if [ -n "$sys_disk" ]; then
            echo "自动检测到系统盘: $sys_disk"
        fi
    fi
    DISKS=()
    for dev in /dev/sd* /dev/nvme*n*; do
        if [ -b "$dev" ]; then
            # 跳过系统盘本身和分区
            if [[ "$dev" == "/dev/${sys_disk}" || "$dev" == "/dev/${sys_disk}"* ]]; then
                echo "跳过系统盘: $dev"
            else
                DISKS+=("$dev")
            fi
        fi
    done
}

# 并行测试参数（可配置）
NUMJOBS=1
IODEPTH=1
RUNTIME=60
SIZE=10G

# 结果保存目录
RESULT_DIR="./fio_results"
mkdir -p "$RESULT_DIR"

# 日志检查结果文件
LOG_CHECK_FILE="$RESULT_DIR/log_check.txt"

# 运行单项 fio 测试
run_fio_test() {
    local dev="$1"
    local test_type="$2"
    local rw="$3"
    local bs="$4"
    # 过滤设备名中的特殊字符，仅保留字母、数字和下划线
    local safe_dev=$(echo "${dev##*/}" | sed 's/[^a-zA-Z0-9_]/_/g')
    local output_file="$RESULT_DIR/${safe_dev}_${test_type}.txt"
    fio --name="${test_type}_${safe_dev}" \
        --filename="$dev" \
        --rw="$rw" \
        --bs="$bs" \
        --numjobs="$NUMJOBS" \
        --iodepth="$IODEPTH" \
        --size="$SIZE" \
        --runtime="$RUNTIME" \
        --time_based \
        --group_reporting \
        --direct=1 \
        --output="$output_file" \
        --output-format=json
}

# 支持并行测试，每块硬盘独立后台运行所有测试
run_fio_tests_parallel() {
    local disks=("$@")
    local pids=()

    for dev in "${disks[@]}"; do
        (
            echo "开始测试硬盘: $dev"
            run_fio_test "$dev" "seq_read" "read" "128k"
            run_fio_test "$dev" "seq_write" "write" "128k"
            run_fio_test "$dev" "rand_read" "randread" "4k"
            run_fio_test "$dev" "rand_write" "randwrite" "4k"
            echo "硬盘 $dev 测试完成，结果保存在 $RESULT_DIR"
        ) &
        pids+=($!)
    done

    for pid in "${pids[@]}"; do
        wait "$pid"
    done
    echo "所有硬盘并行测试完成。"
}

# 日志检查
check_logs() {
    {
        if [ -f /var/log/messages ]; then
            echo "==== /var/log/messages 错误 ===="
            grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*error|I/O error|timeout|offline' /var/log/messages 2>/dev/null
            echo "==== /var/log/messages 故障 ===="
            grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*fail|I/O error|timeout|offline' /var/log/messages 2>/dev/null
        elif [ -f /var/log/syslog ]; then
            echo "==== /var/log/syslog 错误 ===="
            grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*error|I/O error|timeout|offline' /var/log/syslog 2>/dev/null
            echo "==== /var/log/syslog 故障 ===="
            grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*fail|I/O error|timeout|offline' /var/log/syslog 2>/dev/null
        elif command -v journalctl >/dev/null 2>&1; then
            echo "==== journalctl 错误 ===="
            journalctl -b --no-pager 2>/dev/null | grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*error|I/O error|timeout|offline'
            echo "==== journalctl 故障 ===="
            journalctl -b --no-pager 2>/dev/null | grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*fail|I/O error|timeout|offline'
        fi
        echo "==== /var/log/mcelog 错误 ===="
        grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*error|I/O error|timeout|offline' /var/log/mcelog 2>/dev/null
        echo "==== /var/log/mcelog 故障 ===="
        grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*fail|I/O error|timeout|offline' /var/log/mcelog 2>/dev/null
        echo "==== dmesg 错误 ===="
        dmesg | grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*error|I/O error|timeout|offline'
        echo "==== dmesg 故障 ===="
        dmesg | grep -iE '(sd|sata|nvme|disk|error|fail|I/O error|timeout|offline).*fail|I/O error|timeout|offline'
        dmesg | grep -iE 'fail.*(sd|sata|nvme|disk|error|I/O error|timeout|offline)'
    } | tee "$LOG_CHECK_FILE"
}

main() {
    get_non_system_disks
    if [ ${#DISKS[@]} -eq 0 ]; then
        echo "未找到可测试的非系统盘，脚本退出。"
        exit 1
    fi

    if [ "$MODE" = "single" ]; then
        if [ -z "${DISKS[0]}" ]; then
            echo "未找到可测试的非系统盘，脚本退出。"
            exit 1
        fi
        echo "单盘测试模式，仅测试第一块非系统盘：${DISKS[0]}"
        run_fio_tests_parallel "${DISKS[0]}"
    else
        echo "全盘测试模式，测试所有非系统盘：${DISKS[*]}"
        run_fio_tests_parallel "${DISKS[@]}"
    fi
    echo "测试数据已保存在 $RESULT_DIR 目录下。"

    echo "开始检查系统日志中的硬盘相关错误信息..."
    check_logs
    echo "日志检查完成，请人工确认是否有硬盘相关异常。"
    echo "日志检查结果已保存到 $LOG_CHECK_FILE"
}

main "$@"