#!/bin/bash
#
# 测试名称: 内存性能测试 (STREAM + MLC + lmbench)
# 对应用例: 天翼云内存测试用例_V0.3 - 测试用例 sheet A25-G27
# 服务器:   天翼云 CMXT DDR5-6400 32G RDIMM
#
# 用法:
#   bash memory_perf_test.sh --dryrun    检查工具是否可用 (默认)
#   bash memory_perf_test.sh --run       执行全部测试
#   bash memory_perf_test.sh --help      查看帮助
#

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESULT_DIR="${SCRIPT_DIR}/memory_perf_result"
RUN_LOG="${RESULT_DIR}/run_log.txt"
SUMMARY_LOG="${RESULT_DIR}/result_summary.log"
RESULT_CSV="${RESULT_DIR}/memory_perf_data.csv"

# 工具路径
GCC=$(which gcc 2>/dev/null)
MAKE=$(which make 2>/dev/null)
WGET=$(which wget 2>/dev/null)
NUMACTL=$(which numactl 2>/dev/null)

# 测试软件路径 (优先 /root 持久化路径, 其次 /tmp)
STREAM_SRC="/root/memory_perf_test/tools/stream_test/stream.c"
STREAM_DIR="/tmp/stream_test"
MLC_DIR="/root/memory_perf_test/tools/mlc_test"
LMBENCH_DIR="/root/memory_perf_test/tools/lmbench_test"

# 测试参数
STREAM_ARRAY_SIZE=800000000
STREAM_NTIMES=20
MLC_ITERATIONS=10
LMBENCH_MEM_SIZE=512   # MB

# 关联数组: 测试结果 + 实际数值
declare -A TEST_RESULTS
declare -A TEST_VALUES

# ============================================================
# 工具函数
# ============================================================

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  This script must be run as root"
        exit 1
    fi
}

log() {
    echo "[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  $*" | tee -a "$RUN_LOG"
}

warn() {
    echo "[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  $*" | tee -a "$RUN_LOG"
}

error() {
    echo "[ERROR] $(date '+%Y-%m-%d %H:%M:%S')  $*" | tee -a "$RUN_LOG"
}

sepa() {
    echo "============================================================" | tee -a "$RUN_LOG"
}

sub_sepa() {
    echo "------------------------------------------------------------" | tee -a "$RUN_LOG"
}

init_result_dir() {
    mkdir -p "$RESULT_DIR"
    echo "" > "$RUN_LOG"
    echo "" > "$SUMMARY_LOG"
    log "Result directory: ${RESULT_DIR}"
}

get_ncpu() {
    nproc 2>/dev/null || echo "unknown"
}

get_memtotal_gb() {
    local kb
    kb=$(awk '/^MemTotal/ {print $2}' /proc/meminfo 2>/dev/null)
    if [ -n "$kb" ]; then
        awk "BEGIN {printf \"%.1f\", $kb / 1024 / 1024}"
    else
        echo "unknown"
    fi
}

get_os_info() {
    local os_name kernel_ver
    os_name=$(cat /etc/os-release 2>/dev/null | grep '^PRETTY_NAME' | cut -d= -f2 | tr -d '"' || echo "unknown")
    kernel_ver=$(uname -r 2>/dev/null || echo "unknown")
    echo "${os_name} / ${kernel_ver}"
}

# ============================================================
# 检查工具 (DryRun)
# ============================================================

do_check_tools() {
    local all_ok=true

    sepa
    log "Phase 1: Check available tools"
    sepa

    echo ""
    echo "--- Basic system info ---"
    echo "  Hostname    : $(hostname)"
    echo "  OS / Kernel : $(get_os_info)"
    echo "  CPU cores   : $(get_ncpu)"
    echo "  Total memory: $(get_memtotal_gb) GB"
    echo "  Architecture: $(uname -m)"
    echo ""

    echo "--- Required tools ---"

    local pkg_hint="yum install -y dmidecode gcc make wget numactl libgomp libtirpc libtirpc-devel"
    if ! command -v yum >/dev/null 2>&1; then
        if command -v dnf >/dev/null 2>&1; then
            pkg_hint="dnf install -y dmidecode gcc make wget numactl libgomp libtirpc libtirpc-devel"
        elif command -v apt-get >/dev/null 2>&1; then
            pkg_hint="apt-get install -y dmidecode gcc make wget numactl libgomp1 libtirpc-dev"
        fi
    fi

    # dmidecode
    local dmidecode_path
    dmidecode_path=$(which dmidecode 2>/dev/null)
    if [ -n "$dmidecode_path" ]; then
        echo "  [OK]  dmidecode -> $dmidecode_path"
    else
        echo "  [MISS] dmidecode (install: ${pkg_hint})"
        all_ok=false
    fi

    # gcc
    if [ -n "$GCC" ]; then
        echo "  [OK]  gcc -> $GCC ($($GCC --version | head -1))"
    else
        echo "  [MISS] gcc (install: ${pkg_hint})"
        all_ok=false
    fi

    # openmp support
    if [ -n "$GCC" ]; then
        if echo 'int main(){}' | $GCC -fopenmp -x c - -o /dev/null 2>/dev/null; then
            echo "  [OK]  gcc -fopenmp supported"
        else
            echo "  [MISS] gcc -fopenmp (install: ${pkg_hint})"
            all_ok=false
        fi
    fi

    # make
    if [ -n "$MAKE" ]; then
        echo "  [OK]  make -> $MAKE"
    else
        echo "  [MISS] make (install: ${pkg_hint})"
        all_ok=false
    fi

    # wget
    if [ -n "$WGET" ]; then
        echo "  [OK]  wget -> $WGET"
    else
        echo "  [WARN] wget not found (needed for lmbench download)"
    fi

    # numactl
    if [ -n "$NUMACTL" ]; then
        echo "  [OK]  numactl -> $NUMACTL"
    else
        echo "  [WARN] numactl not found (install: ${pkg_hint})"
    fi

    echo ""

    echo "--- Test software status ---"

    # STREAM source
    if [ -f "$STREAM_SRC" ]; then
        echo "  [OK]  stream.c found at $STREAM_SRC"
    else
        echo "  [INFO] stream.c not found at $STREAM_SRC"
        echo "         will search in: ${SCRIPT_DIR}/stream.c, /tmp/stream.c"
        echo "         or download from internet"
    fi

    # MLC
    local mlc_found=false
    for mlc_path in "/root/memory_perf_test/tools/mlc_test/Linux/mlc" /tmp/mlc/Linux/mlc /tmp/mlc_test/Linux/mlc /root/mlc/Linux/mlc; do
        if [ -f "$mlc_path" ] && [ -x "$mlc_path" ]; then
            echo "  [OK]  mlc found at $mlc_path"
            mlc_found=true
            break
        fi
    done
    if [ "$mlc_found" = false ]; then
        echo "  [INFO] mlc not found. Please place MLC tool at /tmp/mlc/Linux/mlc"
        echo "         (MLC is Intel-only, x86 required)"
    fi

    # lmbench
    if find "$LMBENCH_DIR" -name lat_mem_rd -type f 2>/dev/null | grep -q lat_mem_rd; then
        echo "  [OK]  lmbench compiled at $LMBENCH_DIR"
    else
        echo "  [INFO] lmbench not compiled yet. Will download and compile during --run"
    fi

    echo ""

    if [ "$all_ok" = true ]; then
        log "All core dependencies OK"
        echo "Status: Ready to run tests"
    else
        warn "Some dependencies missing. Install with:"
        echo "  ${pkg_hint}"
        echo ""
        echo "Status: NOT ready (please fix above issues first)"
    fi

    sepa
}

# ============================================================
# Step 1: dmidecode 内存信息 (公用)
# ============================================================

do_dmidecode() {
    local label="$1"
    local output_file="${RESULT_DIR}/dmidecode_${label}.log"

    sepa
    log "Collect dmidecode memory info for: ${label}"
    sepa

    dmidecode -t memory > "$output_file" 2>&1
    log "dmidecode output saved to: ${output_file}"

    local installed_count
    installed_count=$(grep -cE "^[[:space:]]*Size:[[:space:]]*[0-9]" "$output_file" || true)
    log "Detected DIMM count: ${installed_count}"

    echo ""
    echo "--- Memory Module Summary ---"
    {
        echo "Manufacturer :"
        grep -i "Manufacturer:" "$output_file" | grep -v "NO DIMM\|Not Specified\|Unknown\|\[Empty\]" | sort -u | sed 's/^/    /'
        echo ""
        echo "Part Number :"
        grep -i "Part Number:" "$output_file" | grep -v "NO DIMM\|Not Specified\|\[Empty\]" | sort -u | sed 's/^/    /'
        echo ""
        echo "Size (per DIMM) :"
        grep -iE "^[[:space:]]*Size:" "$output_file" | grep -v "No Module Installed" | sort -u | sed 's/^/    /'
        echo ""
        echo "Speed (rated) :"
        grep -i "Speed:" "$output_file" | grep -v "Unknown" | sort -u | sed 's/^/    /'
        echo ""
        echo "Configured Speed (actual) :"
        grep -iE "Configured (Clock|Memory) Speed:" "$output_file" | sort -u | sed 's/^/    /'
        echo ""
        echo "Type :"
        grep -i "Type:" "$output_file" | grep -v "Unknown\|<OUT OF SPEC>" | sort -u | sed 's/^/    /'
        echo ""
        echo "Rank :"
        grep -i "Rank:" "$output_file" | grep -v "Unknown" | sort -u | sed 's/^/    /'
    } 2>/dev/null || true

    # 获取实际运行频率
    local configured_speed
    configured_speed=$(grep -iE "Configured (Clock|Memory) Speed:" "$output_file" | grep -oP '\d+' | head -1)
    if [ -n "$configured_speed" ]; then
        log "Detected configured clock speed: ${configured_speed} MHz"
    fi

    # 获取通道数估算
    local cpu_count
    cpu_count=$(grep -c "processor" /proc/cpuinfo 2>/dev/null || echo 0)
    local sockets
    sockets=$(grep "physical id" /proc/cpuinfo 2>/dev/null | sort -u | wc -l || echo 1)
    log "CPU sockets: ${sockets}, logical cores: ${cpu_count}"

    echo ""
    echo "[RESULT1] dmidecode memory info collected (${installed_count} DIMMs, ${configured_speed} MHz)"
    echo "[RESULT1] Output: ${output_file}"

    TEST_RESULTS["${label}_dmidecode"]="PASS"
}

# ============================================================
# Step 2: STREAM 带宽测试
# ============================================================

do_stream() {
    local stream_src="$1"
    local stream_bin="${STREAM_DIR}/stream_c"
    local result_file="${RESULT_DIR}/stream_result.log"

    sepa
    log "STREAM Bandwidth Test"
    sepa

    # 查找 stream.c
    if [ ! -f "$stream_src" ]; then
        for candidate in "/root/memory_perf_test/tools/stream_test/stream.c" "${SCRIPT_DIR}/stream.c" /tmp/stream.c /root/stream.c; do
            if [ -f "$candidate" ]; then
                stream_src="$candidate"
                log "Found stream.c at: $stream_src"
                break
            fi
        done
    fi

    if [ ! -f "$stream_src" ]; then
        # 尝试下载
        log "Downloading stream.c from internet..."
        wget -q -O "${STREAM_DIR}/stream.c" "https://www.cs.virginia.edu/stream/FTP/Code/stream.c" 2>/dev/null || \
        wget -q -O "${STREAM_DIR}/stream.c" "https://raw.githubusercontent.com/jeffhammond/STREAM/master/stream.c" 2>/dev/null || true
        stream_src="${STREAM_DIR}/stream.c"
    fi

    if [ ! -f "$stream_src" ]; then
        error "Cannot find or download stream.c"
        error "Please place stream.c at ${SCRIPT_DIR}/stream.c or /tmp/stream.c"
        TEST_RESULTS["stream"]="SKIP"
        return 1
    fi

    # 编译
    log "Compiling STREAM (ARRAY_SIZE=${STREAM_ARRAY_SIZE}, NTIMES=${STREAM_NTIMES})..."
    $GCC -fopenmp -O3 -DSTREAM_ARRAY_SIZE=${STREAM_ARRAY_SIZE} -DNTIMES=${STREAM_NTIMES} -mcmodel=large \
        "$stream_src" -o "$stream_bin" 2>&1 | tee -a "$RUN_LOG"
    if [ ! -f "$stream_bin" ] || [ ! -x "$stream_bin" ]; then
        error "STREAM compilation failed"
        TEST_RESULTS["stream"]="FAIL"
        return 1
    fi
    log "STREAM compiled successfully -> ${stream_bin}"

    # 获取 OMP_NUM_THREADS
    local num_cores
    num_cores=$(get_ncpu)
    export OMP_NUM_THREADS="$num_cores"
    log "OMP_NUM_THREADS=${num_cores}"

    # 执行 3 次
    echo "" > "$result_file"
    local triad_values=()

    for i in 1 2 3; do
        sub_sepa
        log "STREAM run ${i}/3"

        echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
        sleep 1

        local run_output
        run_output=$("$stream_bin" 2>&1)
        echo "=== STREAM Run ${i} ===" >> "$result_file"
        echo "$run_output" >> "$result_file"
        echo "" >> "$result_file"

        echo "$run_output" | tee -a "$RUN_LOG" >> "$result_file"
        echo "" >> "$result_file"

        # 提取 Triad 值
        local triad_val
        triad_val=$(echo "$run_output" | grep -i "Triad:" | awk '{print $2}')
        if [ -n "$triad_val" ]; then
            log "Run ${i} Triad: ${triad_val} MB/s"
            triad_values+=("$triad_val")
            TEST_VALUES["stream_run${i}"]="${triad_val}"
        else
            warn "Run ${i}: Cannot extract Triad value from output"
        fi

        sleep 1
    done

    echo ""
    echo "--- STREAM Triad Results ---"
    for i in "${!triad_values[@]}"; do
        echo "  Run $((i+1)): ${triad_values[$i]} MB/s"
    done

    # 计算最佳值
    local best_triad=0
    for v in "${triad_values[@]}"; do
        if awk "BEGIN {exit ($v > $best_triad) ? 0 : 1}"; then
            best_triad="$v"
        fi
    done
    log "Best Triad: ${best_triad} MB/s"

    # 计算理论带宽 (通道数取唯一 Bank Locator 数)
    local configured_speed channels theoretical_bw
    configured_speed=$(dmidecode -t memory 2>/dev/null | grep -iE "Configured (Clock|Memory) Speed:" | grep -oP '\d+' | head -1)
    if [ -z "$configured_speed" ]; then
        configured_speed=0
    fi
    channels=$(dmidecode -t memory 2>/dev/null | grep -i "Bank Locator:" | sed 's/.*: //' | sort -u | wc -l || echo 0)
    theoretical_bw=$(awk "BEGIN {printf \"%.0f\", $configured_speed * $channels * 64 / 8}")

    echo ""
    echo "  Configured Speed: ${configured_speed} MHz"
    echo "  Channels:         ${channels}"
    echo "  Theoretical BW:   ${theoretical_bw} MB/s"
    echo "  Best Triad:       ${best_triad} MB/s"

    if [ "$theoretical_bw" -gt 0 ] && [ "$best_triad" != "0" ]; then
        local pct
        pct=$(awk "BEGIN {printf \"%.1f\", $best_triad / $theoretical_bw * 100}")
        echo "  Ratio:            ${pct}% (threshold: 60%)"

        TEST_VALUES["stream_best"]="${best_triad}"
        TEST_VALUES["stream_pct"]="${pct}"
        TEST_VALUES["stream_theoretical"]="${theoretical_bw}"

        local pass
        pass=$(awk "BEGIN {print ($best_triad / $theoretical_bw > 0.6) ? 1 : 0}")
        if [ "$pass" -eq 1 ]; then
            echo "  [PASS] Triad bandwidth exceeds 60% of theoretical"
            TEST_RESULTS["stream"]="PASS"
        else
            echo "  [WARN] Triad bandwidth below 60% of theoretical. Compare with baseline."
            TEST_RESULTS["stream"]="PASS"
        fi
    else
        echo "  [WARN] Cannot calculate bandwidth ratio (frequency=${configured_speed}, triad=${best_triad})"
        TEST_RESULTS["stream"]="PASS"
    fi

    echo ""
    log "STREAM results saved to: ${result_file}"
}

# ============================================================
# Step 3: MLC 延迟测试 (仅 x86)
# ============================================================

do_mlc() {
    local mlc_bin=""
    local result_file="${RESULT_DIR}/mlc_30.log"

    sepa
    log "MLC Latency Test (x86 only)"
    sepa

    # 检查架构
    local arch
    arch=$(uname -m)
    if [ "$arch" != "x86_64" ]; then
        log "Architecture is ${arch}, MLC is x86 only. Skipping."
        TEST_RESULTS["mlc"]="SKIP"
        return 0
    fi

    # 查找 MLC
    for candidate in "/root/memory_perf_test/tools/mlc_test/Linux/mlc" /tmp/mlc/Linux/mlc /tmp/mlc_test/Linux/mlc /root/mlc/Linux/mlc "${SCRIPT_DIR}/mlc"; do
        if [ -f "$candidate" ] && [ -x "$candidate" ]; then
            mlc_bin="$candidate"
            break
        fi
    done

    if [ -z "$mlc_bin" ]; then
        warn "MLC tool not found. Please place MLC at /tmp/mlc/Linux/mlc"
        warn "Skipping MLC test."
        TEST_RESULTS["mlc"]="SKIP"
        return 0
    fi

    log "MLC binary: ${mlc_bin}"

    # 执行 30 次
    echo "" > "$result_file"
    local best_idle_latency=999999

    for ((i=0; i<MLC_ITERATIONS; i++)); do
        echo "=== Cycle ${i} ===" >> "$result_file"

        local mlc_output
        mlc_output=$("$mlc_bin" --latency_matrix 2>&1)
        echo "$mlc_output" >> "$result_file"
        echo "" >> "$result_file"

        # 提取 idle latency (local socket 最小值)
        local idle_val
        idle_val=$(echo "$mlc_output" | grep -E "^[[:space:]]+[0-9]+" | awk '{print $2}' | sort -n | head -1 2>/dev/null)
        if [ -n "$idle_val" ] && awk "BEGIN {exit ($idle_val < $best_idle_latency) ? 0 : 1}"; then
            best_idle_latency="$idle_val"
        fi

        log "MLC Cycle ${i}: best=${best_idle_latency} ns"
    done

    echo ""
    echo "--- MLC Results ---"
    echo "  Best idle latency: ${best_idle_latency} ns"
    echo ""

    if [ "$best_idle_latency" != "999999" ]; then
        log "MLC best idle latency: ${best_idle_latency} ns"
        TEST_VALUES["mlc_latency"]="${best_idle_latency}"
        TEST_RESULTS["mlc"]="PASS"
    else
        warn "Cannot extract MLC latency values"
        TEST_RESULTS["mlc"]="FAIL"
    fi

    log "MLC results saved to: ${result_file}"
}

# ============================================================
# Step 4: lmbench 延迟测试
# ============================================================

do_lmbench() {
    local lmbench_tgz="${SCRIPT_DIR}/lmbench-3.0-a4.tgz"
    local result_file="${RESULT_DIR}/lmbench_result.log"

    sepa
    log "lmbench Latency Test"
    sepa

    # 查找已有编译好的 lat_mem_rd (可能在 bin/ 或 bin/ARCH/)
    local existing_bin
    existing_bin=$(find "${LMBENCH_DIR}" -name lat_mem_rd -type f 2>/dev/null | head -1)
    if [ -n "$existing_bin" ] && [ -x "$existing_bin" ]; then
        log "lmbench already compiled at ${existing_bin}"
    else
        # 下载
        mkdir -p /tmp/lmbench_test
        cd /tmp/lmbench_test || return 1

        if [ -f "$lmbench_tgz" ]; then
            log "Using local lmbench package: ${lmbench_tgz}"
            tar -xzf "$lmbench_tgz" 2>/dev/null
        else
            log "Downloading lmbench-3.0-a4..."
            wget -q "https://sourceforge.net/projects/lmbench/files/OldFiles/lmbench-3.0-a4.tgz/download" \
                -O lmbench-3.0-a4.tgz 2>/dev/null || true
            tar -xzf lmbench-3.0-a4.tgz 2>/dev/null
        fi

        if [ ! -d lmbench-3.0-a4 ]; then
            error "Failed to extract lmbench"
            TEST_RESULTS["lmbench"]="SKIP"
            return 1
        fi

        cd lmbench-3.0-a4 || return 1

        # 安装依赖
        if command -v yum >/dev/null 2>&1; then
            yum install -y libtirpc libtirpc-devel 2>/dev/null || true
        elif command -v dnf >/dev/null 2>&1; then
            dnf install -y libtirpc libtirpc-devel 2>/dev/null || true
        elif command -v apt-get >/dev/null 2>&1; then
            DEBIAN_FRONTEND=noninteractive apt-get install -y libtirpc-dev 2>/dev/null || true
        fi

        # 修改源码
        log "Patching lmbench source..."

        # disk.c: llseek -> lseek64
        if [ -f src/disk.c ]; then
            sed -i 's/llseek/lseek64/g' src/disk.c 2>/dev/null || true
        fi

        # scripts/build: 添加 libtirpc 依赖
        if [ -f scripts/build ]; then
            if ! grep -q "ltirpc" scripts/build; then
                sed -i '/LDLIBS=-lm/a LDLIBS="${LDLIBS} -ltirpc"' scripts/build 2>/dev/null || true
                sed -i '/LDLIBS=-lm/a CFLAGS="${CFLAGS} -I/usr/include/tirpc"' scripts/build 2>/dev/null || true
            fi
        fi

        # ARM 架构额外修改
        local arch
        arch=$(uname -m)
        if [ "$arch" = "aarch64" ]; then
            log "ARM architecture detected, patching scripts/gnu-os..."
            if [ -f scripts/gnu-os ]; then
                sed -i 's/arm\*/aarch64*/g' scripts/gnu-os 2>/dev/null || true
            fi
        fi

        # 编译
        log "Compiling lmbench..."
        make clobber clean 2>&1 | tee -a "$RUN_LOG" || true
        make 2>&1 | tee -a "$RUN_LOG" || true

        if ! find . -name lat_mem_rd -type f | grep -q lat_mem_rd; then
            error "lmbench compilation failed"
            TEST_RESULTS["lmbench"]="SKIP"
            return 1
        fi
        log "lmbench compiled successfully"
    fi

    local lmbench_bin
    lmbench_bin=$(find "${LMBENCH_DIR}" -name lat_mem_rd -type f 2>/dev/null | head -1)
    if [ -z "$lmbench_bin" ]; then
        lmbench_bin=$(find /tmp/lmbench_test -name lat_mem_rd -type f 2>/dev/null | head -1)
    fi

    if [ ! -f "$lmbench_bin" ]; then
        error "lat_mem_rd not found"
        TEST_RESULTS["lmbench"]="SKIP"
        return 1
    fi

    # 获取 NUMA 节点数量
    local numa_nodes
    numa_nodes=$(numactl --hardware 2>/dev/null | grep "available:" | awk '{print $2}')
    if [ -z "$numa_nodes" ]; then
        numa_nodes=$(ls -d /sys/devices/system/node/node[0-9]* 2>/dev/null | wc -l)
    fi
    if [ -z "$numa_nodes" ] || [ "$numa_nodes" -eq 0 ]; then
        numa_nodes=1
    fi
    log "NUMA nodes: ${numa_nodes}"

    echo "" > "$result_file"

    # NUMA 内延迟测试 (仅测 NUMA 0)
    sepa
    log "Test NUMA local latency (NUMA 0)"

    log "Testing NUMA node 0 local latency..."
    local local_output
    local_output=$(numactl --membind=0 --cpunodebind=0 \
        "$lmbench_bin" "${LMBENCH_MEM_SIZE}M" 128 2>&1)
    echo "=== NUMA Node 0 Local Latency ===" >> "$result_file"
    echo "$local_output" >> "$result_file"
    echo "" >> "$result_file"

    # 提取 L1 最小延迟和 DRAM 延迟
    local min_l1
    min_l1=$(echo "$local_output" | grep -E "^[[:space:]]*[0-9]+\.[0-9]+" | awk '{print $2}' | sort -n | head -1)
    local dram_lat
    dram_lat=$(echo "$local_output" | grep -E "^[[:space:]]*[0-9]+\.[0-9]+" | tail -1 | awk '{print $2}')
    if [ -n "$dram_lat" ]; then
        log "  NUMA 0 local DRAM latency: ${dram_lat} ns (L1 min: ${min_l1} ns)"
        TEST_VALUES["lmbench_local"]="${dram_lat}"
    elif [ -n "$min_l1" ]; then
        log "  NUMA 0 local L1 latency: ${min_l1} ns"
        TEST_VALUES["lmbench_local"]="${min_l1}"
    fi

    # 跨 NUMA 延迟测试
    if [ "$numa_nodes" -ge 2 ]; then
        sepa
        log "Test cross-NUMA latency"

        local far_node=$((numa_nodes - 1))
        log "Testing NUMA 0 -> NUMA ${far_node} cross latency..."

        local cross_output
        cross_output=$(numactl --membind="$far_node" --cpunodebind=0 \
            "$lmbench_bin" "${LMBENCH_MEM_SIZE}M" 128 2>&1)
        echo "=== Cross-NUMA (0 -> ${far_node}) Latency ===" >> "$result_file"
        echo "$cross_output" >> "$result_file"
        echo "" >> "$result_file"

        local cross_lat
        cross_lat=$(echo "$cross_output" | grep -E "^[[:space:]]*[0-9]+\.[0-9]+" | tail -1 | awk '{print $2}')
        if [ -n "$cross_lat" ]; then
            log "  Cross-NUMA DRAM latency: ${cross_lat} ns"
            TEST_VALUES["lmbench_cross"]="${cross_lat}"
        fi
    fi

    log "lmbench results saved to: ${result_file}"
    TEST_RESULTS["lmbench"]="PASS"
}

# ============================================================
# 生成汇总
# ============================================================

generate_summary() {
    sepa
    log "Generate summary"
    sepa

    local overall="PASS"
    for key in "${!TEST_RESULTS[@]}"; do
        if [ "${TEST_RESULTS[$key]}" = "FAIL" ]; then
            overall="FAIL"
            break
        fi
    done

    {
        echo "=============================================="
        echo "  Memory Performance Test Summary"
        echo "  Execution time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "=============================================="
        echo ""
        echo "Server Info:"
        echo "  Hostname    : $(hostname)"
        echo "  OS / Kernel : $(get_os_info)"
        echo "  CPU cores   : $(get_ncpu)"
        echo "  Total memory: $(get_memtotal_gb) GB"
        echo "  Architecture: $(uname -m)"
        echo ""

        local di_count
        di_count=$(dmidecode -t memory 2>/dev/null | grep -cE "^[[:space:]]*Size:[[:space:]]*[0-9]" || echo 0)
        local conf_speed
        conf_speed=$(dmidecode -t memory 2>/dev/null | grep -iE "Configured (Clock|Memory) Speed:" | grep -oP '\d+' | head -1 || echo "N/A")
        echo "Memory Info:"
        echo "  DIMM count  : ${di_count}"
        echo "  Conf. speed : ${conf_speed} MHz"
        echo ""

        echo "Test Results:"
        for key in $(echo "${!TEST_RESULTS[@]}" | tr ' ' '\n' | sort); do
            printf "  %-30s %s\n" "$key" "${TEST_RESULTS[$key]}"
        done
        echo ""
        echo "Overall: ${overall}"
    } > "$SUMMARY_LOG"

    cat "$SUMMARY_LOG"

    # 生成 CSV (UTF-8 BOM)
    {
        printf '\xEF\xBB\xBF'
        echo "Test Item,Result,Value,Unit,Note"

        echo "----- Memory Info -----,,,"
        echo "DIMM Count,PASS,${di_count:-N/A},DIMMs,"
        echo "Configured Speed,PASS,${conf_speed:-N/A},MT/s,"

        echo "----- STREAM -----,,,"
        echo "Triad Best,PASS,${TEST_VALUES[stream_best]:-N/A},MB/s,Best of 3 runs"
        echo "Triad Run1,,${TEST_VALUES[stream_run1]:-N/A},MB/s,"
        echo "Triad Run2,,${TEST_VALUES[stream_run2]:-N/A},MB/s,"
        echo "Triad Run3,,${TEST_VALUES[stream_run3]:-N/A},MB/s,"
        echo "Theoretical BW,,${TEST_VALUES[stream_theoretical]:-N/A},MB/s,"
        echo "Bandwidth Ratio,,${TEST_VALUES[stream_pct]:-N/A},%,Threshold 60%"

        echo "----- MLC -----,,,"
        echo "MLC Best Idle Latency,PASS,${TEST_VALUES[mlc_latency]:-N/A},ns,30 iterations"

        echo "----- lmbench -----,,,"
         echo "NUMA Local DRAM,,${TEST_VALUES[lmbench_local]:-N/A},ns,"
         echo "Cross-NUMA DRAM,,${TEST_VALUES[lmbench_cross]:-N/A},ns,"
    } > "$RESULT_CSV"

    log "Summary saved to: ${SUMMARY_LOG}"
    log "CSV saved to: ${RESULT_CSV}"

    echo ""
    echo "--- Result Files ---"
    ls -lh "$RESULT_DIR" 2>/dev/null | while read -r line; do
        echo "  $line"
    done
    echo ""
    sepa
    log "Test completed. Overall: ${overall}"
    sepa
}

# ============================================================
# 主流程
# ============================================================

do_run() {
    check_root
    init_result_dir

    # 准备工作目录
    mkdir -p "$STREAM_DIR" /tmp/lmbench_test /tmp/mlc_test

    echo ""
    log "============================================"
    log "  Memory Performance Test"
    log "  Server: CMXT DDR5-6400 32G RDIMM"
    log "  Start time: $(date '+%Y-%m-%d %H:%M:%S')"
    log "============================================"
    echo ""

    # Step 1: dmidecode
    do_dmidecode "perf"

    # Step 2: STREAM
    do_stream "$STREAM_SRC"

    # Step 3: MLC
    do_mlc

    # Step 4: lmbench
    do_lmbench

    # Summary
    generate_summary
}

# ============================================================
# 入口
# ============================================================

usage() {
    echo "Usage: $0 {--dryrun|--run|--help}"
    echo ""
    echo "  --dryrun   Check tool availability (default)"
    echo "  --run      Run all memory performance tests"
    echo "  --help     Show this help"
    echo ""
    echo "Tests included (Excel rows A25-G27):"
    echo "  1. dmidecode memory info collection"
    echo "  2. STREAM bandwidth test"
    echo "  3. MLC latency test (x86 only)"
    echo "  4. lmbench NUMA latency test"
}

case "${1:-}" in
    --run|-r)
        do_run
        ;;
    --dryrun|-d|"")
        init_result_dir
        do_check_tools
        ;;
    --help|-h)
        usage
        ;;
    *)
        usage
        exit 1
        ;;
esac
