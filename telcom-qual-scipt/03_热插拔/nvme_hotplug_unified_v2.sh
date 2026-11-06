#!/bin/bash
# ==============================================================================
# 脚本名称: nvme_hotplug_unified_v2.sh
# 功能: NVMe hotplug runner for eight workbook cases; manual or automatic slot power
#
#   场景 1: 暴力热插拔 + 不带IO + 快插 (3s)
#   场景 2: 暴力热插拔 + 不带IO + 慢插 (30s)
#   场景 3: 暴力热插拔 + 带IO   + 慢插 (30s)
#   场景 4: 通知式热插拔 + 不带IO + 快插 (3s)
#   场景 5: 通知式热插拔 + 不带IO + 慢插 (30s)
#   场景 6: 通知式热插拔 + 带IO   + 慢插 (30s)
#
# 用法:
#   bash nvme_hotplug_unified_v2.sh --mode violent --io without --speed fast --devices nvme0n1 --loops 10
#   bash nvme_hotplug_unified_v2.sh --mode notified --io with --speed slow --devices nvme0n1 --loops 10
#   bash nvme_hotplug_unified_v2.sh --dryrun --devices nvme0n1
#
# 对应测试用例:
#   NVMe: 暴力热插拔测试(linux系统下不带IO测试,快插)     -> --mode violent --io without --speed fast
#   NVMe: 暴力热插拔测试(linux系统下不带IO测试,慢插)     -> --mode violent --io without --speed slow
#   NVMe: 暴力热插拔测试(linux系统下带IO测试,慢插)       -> --mode violent --io with --speed slow
#   NVMe: 通知式热插拔测试(linux系统下不带IO测试,快插)   -> --mode notified --io without --speed fast
#   NVMe: 通知式热插拔测试(linux系统下不带IO测试,慢插)   -> --mode notified --io without --speed slow
#   NVMe: 通知式热插拔测试(linux系统下带IO测试,慢插)     -> --mode notified --io with --speed slow
#
# Version: v3.5.3 | Date: 2026-10-30
# ==============================================================================

set -o pipefail
RUN_COMMAND=(bash "$0" "$@")

# ==============================================================================
# 0. 参数解析
# ==============================================================================
DRYRUN=false
BATCH=false
BATCH_AUTO=false
SUMMARY_WRITTEN=false
OPERATION=manual
CASE_ID=""
BDFS=""
SPDK_PERF=/root/spdk/build/bin/spdk_nvme_perf
POWER_OFF_PATH=""
POWER_CONTROL_ERROR=""
CYCLE_ERROR=""
POWER_WRITE_TIMEOUT=20
POWER_STATE_TIMEOUT=30
BATCH_ALL=false
MODE=""           # violent | notified | userspace
IO_MODE=""        # with | without
SPEED=""          # fast | slow
LOOPS=10
DEVICES=""        # Explicit namespace names, e.g. nvme0n1,nvme1n1
EXPECT_SPEED=""
EXPECT_WIDTH=""
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_DIR=""
FDM_COLLECTOR=""
PCIEHP_POLL_PATH=/sys/module/pciehp/parameters/pciehp_poll_mode

# Batch 模式：6 种组合及对应文件夹名
declare -A BATCH_COMBOS
BATCH_COMBOS["NVMe：暴力热插拔测试（linux系统下不带IO测试，快插）"]="violent without fast"
BATCH_COMBOS["NVMe：暴力热插拔测试（linux系统下不带IO测试，慢插）"]="violent without slow"
BATCH_COMBOS["NVMe：暴力热插拔测试（linux系统下带IO测试，慢插）"]="violent with slow"
BATCH_COMBOS["NVMe：通知式热插拔测试（linux系统下不带IO测试，快插）"]="notified without fast"
BATCH_COMBOS["NVMe：通知式热插拔测试（linux系统下不带IO测试，慢插）"]="notified without slow"
BATCH_COMBOS["NVMe：通知式热插拔测试（linux系统下带IO测试，慢插）"]="notified with slow"

BATCH_CASE_ORDER=(
    "NVMe：暴力热插拔测试（linux系统下不带IO测试，快插）"
    "NVMe：暴力热插拔测试（linux系统下不带IO测试，慢插）"
    "NVMe：暴力热插拔测试（linux系统下带IO测试，慢插）"
    "NVMe：通知式热插拔测试（linux系统下不带IO测试，快插）"
    "NVMe：通知式热插拔测试（linux系统下不带IO测试，慢插）"
    "NVMe：通知式热插拔测试（linux系统下带IO测试，慢插）"
)

usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Options:
  --case <R059..R066> Select the workbook row (alternative to mode/io/speed)
  --operation <O>   manual (default) | powercycle (slot off/on, no physical pull)
  --bdfs <LIST>     User-space PCI BDFs, alternative to kernel --devices
  --spdk-perf <PATH> SPDK perf binary (default: /root/spdk/build/bin/spdk_nvme_perf)
  --batch-all       Run all eight cases; R066 requires SPDK perf
  --mode <M>        Hotplug mode: violent | notified | userspace
  --io <M>          IO mode: with | without
  --speed <M>       Plug speed: fast (3s wait) | slow (30s wait)
  --loops <N>       Cycles per selected device (default: 10)
  --devices <LIST>  Required explicit namespaces: nvme0n1,nvme1n2
  --expect-speed <S> Expected link speed, e.g. 16GT/s (optional)
  --expect-width <W> Expected link width, e.g. x4 (optional)
  --fdm-collector <PATH> Executable vendor BMC FDM collector (optional)
  --output <DIR>    Output directory (default: auto-generated)
  --batch           Run all 6 hotplug test modes sequentially
  --batch-auto      Alias for --batch --operation powercycle
  --dryrun          Show planned actions without executing
  -h, --help        Show this help

Examples:
  $0 --mode violent --io without --speed fast --devices nvme0n1 --loops 10
  $0 --mode notified --io with --speed slow --devices nvme0n1 --loops 10
  $0 --mode violent --io without --speed slow --devices nvme0n1,nvme1n1 --loops 10
  $0 --dryrun --mode notified --io with --speed slow --devices nvme0n1
  $0 --batch --devices nvme0n1 --loops 10 # Run all 6 modes sequentially
  $0 --dryrun --batch --devices nvme0n1 # Preview batch execution plan
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --mode|--io|--speed|--loops|--devices|--output|--expect-speed|--expect-width|--fdm-collector|--case|--operation|--bdfs|--spdk-perf)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || { echo "Missing value for $1" >&2; exit 2; } ;;
    esac
    case "$1" in
        --case) CASE_ID="$2"; shift 2 ;;
        --operation) OPERATION="$2"; shift 2 ;;
        --bdfs) BDFS="$2"; shift 2 ;;
        --spdk-perf) SPDK_PERF="$2"; shift 2 ;;
        --batch-all) BATCH_ALL=true; BATCH=true; shift ;;
        --mode)       MODE="$2"; shift 2 ;;
        --io)         IO_MODE="$2"; shift 2 ;;
        --speed)      SPEED="$2"; shift 2 ;;
        --loops)      LOOPS="$2"; shift 2 ;;
        --devices)    DEVICES="$2"; shift 2 ;;
        --output)     OUTPUT_DIR="$2"; shift 2 ;;
        --fdm-collector) FDM_COLLECTOR="$2"; shift 2 ;;
        --expect-speed) EXPECT_SPEED="$2"; shift 2 ;;
        --expect-width) EXPECT_WIDTH="$2"; shift 2 ;;
        --batch)      BATCH=true; shift ;;
        --batch-auto) BATCH_AUTO=true; BATCH=true; OPERATION=powercycle; shift ;;
        --dryrun)     DRYRUN=true; shift ;;
        -h|--help)    usage ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

if [[ -n "$CASE_ID" ]]; then
    case "$CASE_ID" in
        R059|59) MODE=violent; IO_MODE=without; SPEED=fast; CASE_ID=R059 ;;
        R060|60) MODE=violent; IO_MODE=without; SPEED=slow; CASE_ID=R060 ;;
        R061|61) MODE=violent; IO_MODE=with; SPEED=slow; CASE_ID=R061 ;;
        R062|62) MODE=notified; IO_MODE=without; SPEED=fast; CASE_ID=R062 ;;
        R063|63) MODE=notified; IO_MODE=without; SPEED=slow; CASE_ID=R063 ;;
        R064|64) MODE=notified; IO_MODE=with; SPEED=slow; CASE_ID=R064 ;;
        R065|65) MODE=userspace; IO_MODE=without; SPEED=slow; CASE_ID=R065 ;;
        R066|66) MODE=userspace; IO_MODE=with; SPEED=slow; CASE_ID=R066 ;;
        *) echo "Unknown workbook case: $CASE_ID" >&2; exit 2 ;;
    esac
fi
if [[ -z "$CASE_ID" && "$BATCH" == false ]]; then
    case "$MODE $IO_MODE $SPEED" in
        'violent without fast') CASE_ID=R059 ;;
        'violent without slow') CASE_ID=R060 ;;
        'violent with slow') CASE_ID=R061 ;;
        'notified without fast') CASE_ID=R062 ;;
        'notified without slow') CASE_ID=R063 ;;
        'notified with slow') CASE_ID=R064 ;;
        'userspace without slow') CASE_ID=R065 ;;
        'userspace with slow') CASE_ID=R066 ;;
    esac
fi
[[ "$OPERATION" == manual || "$OPERATION" == powercycle ]] || exit 2
RESULT_METHOD=$OPERATION
[[ "$OPERATION" == powercycle ]] && RESULT_METHOD=slot_power
if [[ "$MODE" == userspace && -n "$BDFS" ]]; then
    [[ "$BDFS" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7](,[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7])*$ ]] || exit 2
else
    [[ "$DEVICES" =~ ^nvme[0-9]+n[0-9]+(,nvme[0-9]+n[0-9]+)*$ ]] || { echo "Specify --devices nvme0n1[,nvme1n2...]" >&2; exit 2; }
fi

LINK_ARGS=(--operation "$OPERATION" --spdk-perf "$SPDK_PERF")
[[ -n "$FDM_COLLECTOR" ]] && LINK_ARGS+=(--fdm-collector "$FDM_COLLECTOR")
[[ -n "$EXPECT_SPEED" ]] && LINK_ARGS+=(--expect-speed "$EXPECT_SPEED")
[[ -n "$EXPECT_WIDTH" ]] && LINK_ARGS+=(--expect-width "$EXPECT_WIDTH")

# Validate selection and counts before any batch dispatch or device operations.
[[ "$LOOPS" =~ ^[1-9][0-9]*$ ]] || { echo "--loops must be a positive integer" >&2; exit 2; }
[[ -z "$EXPECT_SPEED" || "$EXPECT_SPEED" =~ ^[0-9]+([.][0-9]+)?GT/s$ ]] || exit 2
[[ -z "$EXPECT_WIDTH" || "$EXPECT_WIDTH" =~ ^x[0-9]+$ ]] || exit 2
if $BATCH_ALL; then
    BATCH_COMBOS["R065_userspace_withoutIO"]="userspace without slow"
    BATCH_COMBOS["R066_userspace_withIO"]="userspace with slow"
    BATCH_CASE_ORDER+=(R065_userspace_withoutIO R066_userspace_withIO)
fi

# ==============================================================================
# 0.1 DryRun 模式 (提前输出，不需要 root)
# ==============================================================================
if $DRYRUN; then
    echo "============================================================"
    echo " DRYRUN MODE - No actual operations will be performed"
    echo "============================================================"
    echo ""
    echo "Planned Configuration:"
    echo "  Operation: $OPERATION"
    echo "  Result method: $RESULT_METHOD"
    echo "  Mode:    ${MODE:-<required>}"
    if [[ "$MODE" == userspace ]]; then
        echo "User-space plan: selected-BDF driver binding, SN verification, 10s hotplug; R065 auto + manual switch phases; R066 SPDK pre/post IO."
        echo "BDFs=$BDFS devices=$DEVICES perf=$SPDK_PERF"
        exit 0
    fi
    echo "  IO:      ${IO_MODE:-<required>}"
    echo "  Speed:   ${SPEED:-<required>}"
    echo "  Loops per device: $LOOPS"
    echo "  Devices: $DEVICES"
    echo ""
    echo "Planned Steps (per loop per device):"
    echo "  1. Collect initial state (smartctl -x, lspci -vvvxxx, fdisk -l, dmesg, BMC SEL)"
    echo "  2. Partition: 10GB p1 (ext4+data+MD5) + remaining p2"

    if [[ "$MODE" == "notified" ]]; then
        echo "  3. [NOTIFIED] echo 0 > /sys/bus/pci/slots/<slot>/power"
        echo "  4. Wait for device node to disappear, confirm LED status"
    else
        echo "  3. [VIOLENT] Operation=$OPERATION (manual pull or slot power off)"
    fi

    if [[ "$SPEED" == "fast" ]]; then
        echo "  5. Wait 3s before insert prompt"
    else
        echo "  5. Wait 30s before insert prompt"
    fi

    if [[ "$IO_MODE" == "with" ]]; then
        echo "  5b. Start background FIO on all other NVMe drives (results retained)"
        echo "  5c. Target p2: violent seq rw 50/50; notified seq write"
    fi

    echo "  6. Operation=$OPERATION: manual insert prompt or slot power on"

    if [[ "$MODE" == "notified" ]]; then
        echo "  7. [NOTIFIED] Physical insertion; no power=1 command"
        echo "  8. PCI rescan + udevadm settle"
    fi

    echo "  9. Rediscover device (SN), verify PCIe link speed & width (lspci -vvvxxx)"
    echo " 10. Mount partition 1, verify MD5 checksum"
    echo " 11. SMART check on target drive"
    echo " 12. Collect post-insert: fdisk -l (all), SMART (all drives), dmesg, BMC SEL"
    echo " 13. Neighbor IO check (verify all other drives present & accessible)"
    echo " 14. Stop background IO, cleanup"

    if [[ "$MODE" == "notified" ]]; then
        echo ""
        echo "Slot Power Control Check:"
        echo "  Will scan /sys/bus/pci/slots/*/address for each NVMe BDF"
    fi

    echo ""
    echo "Output Files:"
    echo "  run_log.txt                         - Full timestamped execution log"
    echo "  result_summary.log                  - Structured execution summary; case review required"
    echo "  final_results.csv                   - CSV report (UTF-8 BOM)"
    echo "  final_dmesg.log                     - Final dmesg snapshot"
    echo "  Drive_<Model>_<SN>/Loop_N/"
    echo "    01_initial_smart.txt              - Pre-test SMART (target)"
    echo "    01_initial_lspci.txt              - Pre-test lspci -vvvxxx (target)"
    echo "    01_dmesg_cleared.txt              - Cleared dmesg backup"
    echo "    01_bmc_sel_initial.txt            - Pre-test BMC SEL"
    echo "    01_fdisk_all.txt                  - Pre-test fdisk -l (all drives)"
    echo "    02_md5_pre.txt                    - MD5 before pull"
    echo "    03_before_pull_smart.txt          - SMART just before pull"
    echo "    fio_target.json                   - Target FIO result (with IO only)"
    echo "    mount_error.log                   - Mount error log"
    echo "    04_after_insert_lspci.txt         - Post-insert lspci -vvvxxx (target)"
    echo "    05_md5_post.txt                   - MD5 after insert"
    echo "    05_after_insert_smart.txt         - Post-insert SMART (target)"
    echo "    06_dmesg_after.log                - Post-insert dmesg"
    echo "    06_fdisk_all.log                  - Post-insert fdisk -l (all drives)"
    echo "    06_smart_<nvmeXnY>.txt            - Post-insert SMART (each drive)"
    echo "    06_bmc_sel_after.log              - Post-insert BMC SEL"
    echo ""

    if [[ -z "$MODE" || -z "$IO_MODE" || -z "$SPEED" ]]; then
        echo "WARNING: --mode, --io, --speed are required for execution."
        echo "         Provide them to see more specific dryrun output."
    fi

    if [[ "$SPEED" == "fast" && "$IO_MODE" == "with" ]]; then
        echo ""
        echo "WARNING: --speed fast + --io with is not supported."
        echo "         Use --speed slow when testing with IO."
    fi

    if $BATCH; then
        echo ""
        echo "============================================================"
        echo " BATCH PLAN - ${#BATCH_CASE_ORDER[@]} modes will run sequentially:"
        echo "============================================================"
        for case_name in "${BATCH_CASE_ORDER[@]}"; do
            read m io sp <<< "${BATCH_COMBOS[$case_name]}"
            echo "  -> $case_name"
            echo "     --mode $m --io $io --speed $sp --loops $LOOPS --devices $DEVICES --operation $OPERATION"
        done
        echo ""
        echo "Output parent dir: Test_Result_Batch_<timestamp>/"
        for case_name in "${BATCH_CASE_ORDER[@]}"; do
            echo "  $case_name/"
        done
    fi

    exit 0
fi

# ==============================================================================
# 0.15 Batch 模式 (实际执行)
# ==============================================================================
if $BATCH; then
    BATCH_PARENT="${SCRIPT_DIR}/Test_Result_Batch_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$BATCH_PARENT"

    echo "============================================================"
    echo " BATCH MODE - ${#BATCH_CASE_ORDER[@]} cases, operation=$OPERATION"
    echo " Output: $BATCH_PARENT"
    echo "============================================================"

    BATCH_FAIL_COUNT=0
    BATCH_SNS=()
    IFS=',' read -ra batch_names <<< "$DEVICES"
    for batch_name in "${batch_names[@]}"; do
        batch_sn=$(lsblk -dn -o SERIAL "/dev/$batch_name")
        [[ -n "$batch_sn" ]] || { echo "Cannot resolve batch SN: $batch_name" >&2; exit 1; }
        BATCH_SNS+=("$batch_sn")
    done
    for case_name in "${BATCH_CASE_ORDER[@]}"; do
        read m io sp <<< "${BATCH_COMBOS[$case_name]}"
        echo ""
        echo ">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>"
        echo " BATCH: Starting [$case_name]"
        echo "        Mode=$m IO=$io Speed=$sp Loops=$LOOPS"
        echo ">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>"

        batch_devices=()
        for batch_sn in "${BATCH_SNS[@]}"; do
            batch_matches=()
            for batch_dev in /dev/nvme*n[0-9]*; do
                [[ -b "$batch_dev" && "${batch_dev##*/}" =~ ^nvme[0-9]+n[0-9]+$ ]] || continue
                [[ "$(lsblk -dn -o SERIAL "$batch_dev")" == "$batch_sn" ]] && batch_matches+=("${batch_dev##*/}")
            done
            (( ${#batch_matches[@]} == 1 )) || { echo "Batch target missing/ambiguous: $batch_sn" >&2; exit 1; }
            batch_devices+=("${batch_matches[0]}")
        done
        batch_device_list=$(IFS=,; echo "${batch_devices[*]}")
        bash "$0" --mode "$m" --io "$io" --speed "$sp" \
            --loops "$LOOPS" --devices "$batch_device_list" "${LINK_ARGS[@]}" \
            --output "${BATCH_PARENT}/${case_name}"

        if [[ $? -ne 0 ]]; then
            echo "  BATCH: [$case_name] FAILED"
            ((BATCH_FAIL_COUNT++))
            if [[ -f "$BATCH_PARENT/$case_name/power_control_timeout.flag" ]]; then
                echo "  BATCH STOPPED: slot power write timed out; remaining cases were not started."
                break
            fi
        else
            echo "  BATCH: [$case_name] PASSED"
        fi
    done

    echo ""
    echo "============================================================"
    echo " BATCH COMPLETE: $BATCH_FAIL_COUNT mode(s) failed"
    echo " Results: $BATCH_PARENT"
    echo "============================================================"
    exit $BATCH_FAIL_COUNT
fi

# ==============================================================================
# 0.2 参数校验
# ==============================================================================
if [[ "$MODE" != "violent" && "$MODE" != "notified" && "$MODE" != userspace ]]; then
    echo "ERROR: --mode must be violent, notified or userspace"
    exit 2
fi
if [[ "$IO_MODE" != "with" && "$IO_MODE" != "without" ]]; then
    echo "ERROR: --io must be 'with' or 'without'"
    exit 2
fi
if [[ "$SPEED" != "fast" && "$SPEED" != "slow" ]]; then
    echo "ERROR: --speed must be 'fast' or 'slow'"
    exit 2
fi

# 快插不支持带IO (根据原有用例设计，带IO只有慢插)
if [[ "$SPEED" == "fast" && "$IO_MODE" == "with" ]]; then
    echo "ERROR: --speed fast is not supported with --io with (use --speed slow)"
    exit 1
fi

# ==============================================================================
# 0.3 Root 权限检查
# ==============================================================================
if [[ $EUID -ne 0 ]]; then
    echo "ERROR: This script must be run as root."
    exit 1
fi

# ==============================================================================
# 1. 工具解析与环境初始化
# ==============================================================================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

resolve_tool() {
    local tool=$1
    local path=$(command -v "$tool" 2>/dev/null)
    if [[ -z "$path" ]]; then
        echo "ERROR: '$tool' not found. Please install it first." >&2
        return 1
    fi
    echo "$path"
}

[[ -z "$FDM_COLLECTOR" || -x "$FDM_COLLECTOR" ]] || { echo "FDM collector is not executable: $FDM_COLLECTOR" >&2; exit 2; }
TOOL_LSPCI=$(resolve_tool lspci) || exit 1
TOOL_IPMITOOL=$(resolve_tool ipmitool) || exit 1
TOOL_LSBLK=$(resolve_tool lsblk) || exit 1
TOOL_PYTHON=$(resolve_tool python3) || exit 1
TOOL_NVME=$(resolve_tool nvme) || exit 1
for required_tool in udevadm diff grep awk cut readlink tee mktemp date sync timeout mountpoint dirname basename stat; do
    resolve_tool "$required_tool" >/dev/null || exit 1
done
if [[ "$MODE" != userspace ]]; then
    TOOL_SMARTCTL=$(resolve_tool smartctl) || exit 1
    TOOL_PARTED=$(resolve_tool parted) || exit 1
    TOOL_WIPEFS=$(resolve_tool wipefs) || exit 1
    TOOL_MKFS=$(resolve_tool mkfs.ext4) || exit 1
    TOOL_MD5SUM=$(resolve_tool md5sum) || exit 1
    resolve_tool fdisk >/dev/null || exit 1
    if [[ "$IO_MODE" == with ]]; then TOOL_FIO=$(resolve_tool fio) || exit 1; fi
fi

# ==============================================================================
# 2. 基础配置
# ==============================================================================
DATE_TAG=$(date +%Y%m%d_%H%M%S)
if [[ -z "$OUTPUT_DIR" ]]; then
    MODE_LABEL="hotplug_${MODE}_${IO_MODE}IO_${SPEED}"
    OUTPUT_DIR="${SCRIPT_DIR}/Test_Result_${MODE_LABEL}_${DATE_TAG}"
fi
mkdir "$OUTPUT_DIR" || { echo "Output directory already exists or cannot be created: $OUTPUT_DIR" >&2; exit 1; }

MOUNT_POINT=$(mktemp -d /mnt/nvme_hotplug_test.XXXXXX) || exit 1

# 等待时间配置
if [[ "$SPEED" == "fast" ]]; then
    WAIT_AFTER_PULL=3
    WAIT_AFTER_INSERT=5
else
    WAIT_AFTER_PULL=30
    WAIT_AFTER_INSERT=20
fi

if [[ "$MODE" == userspace ]]; then WAIT_AFTER_PULL=10; fi

# 期望的链路状态
# EXPECT_SPEED and EXPECT_WIDTH are optional CLI expectations.

# ==============================================================================
# 3. 日志系统
# ==============================================================================
RUN_LOG="${OUTPUT_DIR}/run_log.txt"
SUMMARY_LOG="${OUTPUT_DIR}/result_summary.log"
CSV_FILE="${OUTPUT_DIR}/final_results.csv"

# 写入 UTF-8 BOM
printf '\xEF\xBB\xBF' > "$CSV_FILE"
echo "Loop,Device,Slot,BDF,SN,Model,Mode,Result,LinkSpeed,LinkWidth,MD5,SMART,Details,ExecutionMethod,Phase" >> "$CSV_FILE"

# 日志函数
log_run() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "$msg"
}

log_summary() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "$msg" >> "$SUMMARY_LOG"
    echo "$msg"
}

# 双输出
exec > >(tee -a "$RUN_LOG") 2>&1
printf "Command:"
printf " %q" "${RUN_COMMAND[@]}"
printf "\nStarted=%s\n" "$(date -Is)"
PS4='+ $(date -Is) ${LINENO}: '
set -x
cleanup_exit() {
    local rc=$?
    set +x
    kill_all_fio
    if declare -F restore_userspace_power >/dev/null; then restore_userspace_power || rc=1; fi
    if [[ -n "$POWER_OFF_PATH" ]]; then
        slot_power_write 1 "$POWER_OFF_PATH" "$OUTPUT_DIR" cleanup_restore || rc=1
        POWER_OFF_PATH=""
    fi
    if declare -F restore_userspace_bindings >/dev/null; then restore_userspace_bindings || rc=1; fi
    if ! $SUMMARY_WRITTEN && declare -F generate_summary >/dev/null && declare -p RESULT_OVERALL >/dev/null 2>&1; then
        generate_summary
    fi
    dmesg > "$OUTPUT_DIR/exit_dmesg.log" 2>&1
    "$TOOL_IPMITOOL" sel elist > "$OUTPUT_DIR/exit_bmc_sel.log" 2>&1
    umount "${MOUNT_POINT}_p2" 2>/dev/null
    umount "$MOUNT_POINT" 2>/dev/null
    rmdir "${MOUNT_POINT}_p2" "$MOUNT_POINT" 2>/dev/null
    printf 'Finished=%s ExitCode=%s\n' "$(date -Is)" "$rc" | tee "$OUTPUT_DIR/exit_status.txt"
    trap - EXIT
    exit "$rc"
}
trap cleanup_exit EXIT

# ==============================================================================
# 4. 辅助函数
# ==============================================================================

# 4.1 获取 PCI BDF
get_bdf() {
    local dev_name=$1
    local sys_link=$(readlink -f "/sys/class/block/${dev_name}/device/device" 2>/dev/null)
    if [[ -z "$sys_link" ]]; then
        sys_link=$(readlink -f "/sys/class/block/${dev_name}/device" 2>/dev/null)
    fi
    if [[ -z "$sys_link" ]]; then
        return 1
    fi
    echo "$sys_link" | grep -oE "[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]" | tail -n 1
}

# 4.2 根据 BDF 查找 Slot Power 路径 (通知式专用)
find_slot_power() {
    local bdf=$1 node candidate slot_dir addr
    node=$(readlink -f "/sys/bus/pci/devices/$bdf")
    # A hotplug slot may belong to an upstream root/switch port, not the endpoint.
    while [[ "$node" == /sys/devices/* ]]; do
        candidate=${node##*/}
        if [[ "$candidate" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]$ ]]; then
            for slot_dir in /sys/bus/pci/slots/*; do
                [[ -r "$slot_dir/address" && -e "$slot_dir/power" ]] || continue
                read -r addr < "$slot_dir/address"
                if [[ "${candidate%.*}" == "$addr" || "$candidate" == "$addr" ]]; then
                    echo "$slot_dir/power"
                    return 0
                fi
            done
        fi
        node=${node%/*}
    done
    echo ERROR_NOT_FOUND
    return 1
}

# 4.3 获取 Physical Slot 号
get_physical_slot() {
    local bdf=$1
    if [[ "$bdf" == "ERROR_BDF" ]]; then echo "Unknown"; return; fi
    local slot=$($TOOL_LSPCI -vvv -s "$bdf" 2>/dev/null | grep "Physical Slot:" | awk -F: '{print $2}' | xargs)
    if [[ -z "$slot" ]]; then
        local power_path
        power_path=$(find_slot_power "$bdf") && slot=$(basename "$(dirname "$power_path")")
    fi
    echo "${slot:-N/A}"
}

# 4.4 通过 SN 查找设备
find_dev_by_sn() {
    local target_sn=$1 d
    # A returning namespace can be named n2 while an old mount holds n1.
    for d in /dev/nvme*n[0-9]*; do
        [[ -b "$d" && "${d##*/}" =~ ^nvme[0-9]+n[0-9]+$ ]] || continue
        local sn=$($TOOL_LSBLK -dn -o SERIAL "$d" 2>/dev/null)
        if [[ "$sn" == "$target_sn" ]]; then
            echo "$d"
            return 0
        fi
    done
    return 1
}

# 4.5 获取设备信息
get_device_info() {
    local dev=$1
    local name=${dev##*/}
    local sn=$($TOOL_LSBLK -dn -o SERIAL "$dev" 2>/dev/null)
    local model=$($TOOL_LSBLK -dn -o MODEL "$dev" 2>/dev/null | tr ' ' '_')
    local bdf=$(get_bdf "$name")
    local slot=$(get_physical_slot "$bdf")
    echo "${sn}|${model}|${bdf}|${slot}"
}

# 4.6 SMART 健康检查
capture_smart() {
    local dev=$1 output=$2 rc
    "$TOOL_SMARTCTL" -x "$dev" > "$output" 2>&1
    rc=$?
    printf '%s|smartctl_exit=%s\n' "$output" "$rc" >> "$OUTPUT_DIR/evidence_exit_codes.txt"
    (( (rc & 7) == 0 ))
}

check_smart() {
    local dev=$1 smart_log=$2 crit
    if ! capture_smart "$dev" "$smart_log"; then
        echo NOT_CHECKED
        return
    fi
    crit=$(grep -i "Critical Warning" "$smart_log" | awk '{print $NF}')
    if [[ "$crit" =~ ^(0x)?0+$ ]]; then
        echo PASS
    elif [[ -n "$crit" ]]; then
        echo FAIL
    else
        echo NOT_CHECKED
    fi
}

# 4.7 校验 PCIe Link 状态
check_link() {
    local bdf=$1
    local lspci_out=$($TOOL_LSPCI -vvv -s "$bdf" 2>/dev/null)
    local cur_speed=$(echo "$lspci_out" | grep "LnkSta:" | grep -o "Speed [^,]*" | awk '{print $2}')
    local cur_width=$(echo "$lspci_out" | grep "LnkSta:" | grep -o "Width [^,]*" | awk '{print $2}')

    if [[ -z "$cur_speed" || -z "$cur_width" ]]; then
        echo "NOT_CHECKED|${cur_speed:-N/A}|${cur_width:-N/A}"
        return
    fi
    if [[ -z "$EXPECT_SPEED" && -z "$EXPECT_WIDTH" ]]; then
        echo "RECORDED|$cur_speed|$cur_width"
        return
    fi
    if [[ ( -z "$EXPECT_SPEED" || "$cur_speed" == "$EXPECT_SPEED" ) && ( -z "$EXPECT_WIDTH" || "$cur_width" == "$EXPECT_WIDTH" ) ]]; then
        echo "PASS|${cur_speed}|${cur_width}"
    else
        echo "FAIL|${cur_speed:-N/A}|${cur_width:-N/A}"
    fi
}

# 4.8 FIO 进程管理
BG_FIO_PIDS=""
TARGET_FIO_PID=""

kill_all_fio() {
    local pid
    for pid in $BG_FIO_PIDS; do
        stop_owned_fio "$pid" "$OUTPUT_DIR/fio_cleanup_exit.txt" || :
    done
    BG_FIO_PIDS=""
    if [[ -n "$TARGET_FIO_PID" ]]; then
        stop_owned_fio "$TARGET_FIO_PID" "$OUTPUT_DIR/fio_cleanup_exit.txt" || :
        TARGET_FIO_PID=""
    fi
}

# Confirm an observation that cannot be inferred from logical PCI removal.
confirm_field() {
    local prompt=$1 output=$2 reply
    if [[ "$OPERATION" == powercycle ]]; then
        printf "%s|powercycle|Field observation not performed: %s\n" "$(date -Is)" "$prompt" >> "$output"
        return 0
    fi
    printf '%s\n' "$prompt"
    read -r -p 'Enter y after the observation/action is complete, or n to stop: ' reply < /dev/tty || return 1
    printf '%s|%s|%s\n' "$(date -Is)" "$reply" "$prompt" >> "$output"
    [[ "$reply" == y || "$reply" == Y ]]
}

owned_fio_bytes() {
    local pid=$1 child
    for child in "$pid" $(cat "/proc/$pid/task/$pid/children" 2>/dev/null); do
        [[ -r "/proc/$child/io" ]] || continue
        awk '/^(read_bytes|write_bytes):/ {total += $2} END {printf "%.0f\n", total}' "/proc/$child/io"
    done | awk '{total += $1} END {printf "%.0f\n", total}'
}

wait_io_progress() {
    local pid=$1 dev=$2 output=$3 before now attempt io_before io_now
    before=$(awk '{printf "%.0f\n", $3+$7}' "/sys/class/block/${dev##*/}/stat") || return 1
    io_before=$(owned_fio_bytes "$pid")
    for ((attempt=0; attempt<120; attempt++)); do
        kill -0 "$pid" 2>/dev/null || { CYCLE_ERROR="IO_Not_Ready_${dev##*/}"; log_run "IO process exited before load: pid=$pid device=$dev"; return 1; }
        sleep 1
        kill -0 "$pid" 2>/dev/null || { CYCLE_ERROR="IO_Not_Ready_${dev##*/}"; log_run "IO process exited before load: pid=$pid device=$dev"; return 1; }
        now=$(awk '{printf "%.0f\n", $3+$7}' "/sys/class/block/${dev##*/}/stat") || return 1
        io_now=$(owned_fio_bytes "$pid")
        if [[ "$before" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ ]] && (( now > before && io_now > io_before )); then
            printf '%s|%s|pid=%s|sectors_before=%s|sectors_after=%s|fio_bytes_before=%s|fio_bytes_after=%s\n' "$(date -Is)" "$dev" "$pid" "$before" "$now" "$io_before" "$io_now" >> "$output"
            return 0
        fi
    done
    CYCLE_ERROR="IO_Not_Ready_${dev##*/}"
    log_run "IO did not reach the device within 120 seconds: $dev"
    return 1
}

stop_owned_fio() {
    local pid=$1 output=$2 count rc
    kill -INT "$pid" 2>/dev/null || :
    for ((count=0; count<30; count++)); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill -TERM "$pid" 2>/dev/null || :
        sleep 2
    fi
    if kill -0 "$pid" 2>/dev/null; then
        kill -KILL "$pid" 2>/dev/null || :
        sleep 1
    fi
    if kill -0 "$pid" 2>/dev/null; then
        printf 'pid=%s|stop_timeout\n' "$pid" >> "$output"
        return 1
    fi
    wait "$pid"
    rc=$?
    printf 'pid=%s|exit=%s\n' "$pid" "$rc" >> "$output"
    return 0
}

# fio JSON carries job errors and actual completed I/O, unlike process presence.
check_fio_json() {
    "$TOOL_PYTHON" - "$1" <<'PY_FIO'
import json, re, sys
try:
    raw = open(sys.argv[1], encoding="utf-8").read()
    # fio 3.29 prepends this diagnostic when an owned job is stopped.
    # Unknown preambles, malformed JSON and actual job errors still fail.
    raw = re.sub(r"\A\s*(?:fio: terminating on signal \d+[ \t]*\r?\n\s*)+", "", raw)
    data = json.loads(raw)
    jobs = data.get("jobs", [])
    valid = bool(jobs)
    for job in jobs:
        ios = sum(job.get(direction, {}).get("total_ios", 0) for direction in ("read", "write"))
        error = job.get("error", -1)
        print("job=%s error=%s total_ios=%s" % (job.get("jobname"), error, ios))
        valid = valid and error == 0 and ios > 0
    sys.exit(0 if valid else 1)
except (OSError, ValueError, TypeError) as exc:
    print("fio result unavailable: %s" % exc)
    sys.exit(1)
PY_FIO
}

declare -a BG_FIO_LOGS BG_FIO_DEVS
BG_IO_OK=true
start_bg_io() {
    local exclude_dev=$1 loop_dir=$2 bg_dev pid
    BG_FIO_PIDS=""
    BG_FIO_LOGS=()
    BG_FIO_DEVS=()
    BG_IO_OK=true
    for bg_dev in /dev/nvme*n[0-9]*; do
        [[ -b "$bg_dev" && "${bg_dev##*/}" =~ ^nvme[0-9]+n[0-9]+$ && "$bg_dev" != "$exclude_dev" ]] || continue
        local io_log="$loop_dir/fio_neighbor_${bg_dev##*/}.json"
        "$TOOL_FIO" --name="bg_${bg_dev##*/}" --filename="$bg_dev" \
            --ioengine=libaio --direct=1 --rw=randread --bs=1024k \
            --iodepth=32 --numjobs=1 --time_based --runtime=86400 \
            --group_reporting --output-format=json --output="$io_log" \
            > "$io_log.stdout" 2> "$io_log.stderr" &
        pid=$!
        BG_FIO_PIDS="$BG_FIO_PIDS $pid"
        BG_FIO_LOGS+=("$io_log")
        BG_FIO_DEVS+=("$bg_dev")
        printf "%s|SN=%s|BDF=%s|pid=%s|json=%s\n" "$bg_dev" "$($TOOL_LSBLK -dn -o SERIAL "$bg_dev")" "$(get_bdf "${bg_dev##*/}")" "$pid" "$io_log" >> "$loop_dir/fio_neighbor_inventory.txt"
        wait_io_progress "$pid" "$bg_dev" "$loop_dir/io_ready.txt" || return 1
    done
}

finish_bg_io() {
    local loop_dir=$1 pid idx=0
    for pid in $BG_FIO_PIDS; do
        # Must remain alive until reinsertion; early exits are not a successful stress run.
        kill -0 "$pid" 2>/dev/null || BG_IO_OK=false
        stop_owned_fio "$pid" "$loop_dir/fio_neighbor_exit.txt" || BG_IO_OK=false
        check_fio_json "${BG_FIO_LOGS[$idx]}" >> "$loop_dir/fio_neighbor_checks.txt" 2>&1 || BG_IO_OK=false
        ((idx++))
    done
    BG_FIO_PIDS=""
}

# ==============================================================================
slot_power_write() {
    local value=$1 path=$2 evidence=$3 label=$4 result cancel writer seconds
    local actual deadline write_rc
    result="$evidence/power_write_$label.result"
    cancel="$evidence/power_write_$label.cancel"
    rm -f "$result" "$cancel"
    printf 'Requested=%s Path=%s Started=%s\n' "$value" "$path" "$(date -Is)" > "$evidence/power_write_$label.status"
    (
        local writer_rc restore_rc=0
        printf '%s\n' "$value" > "$path"
        writer_rc=$?
        if [[ "$value" == 0 && "$writer_rc" -eq 0 && -f "$cancel" ]]; then
            printf '1\n' > "$path"
            restore_rc=$?
            printf 'LateRestoreExit=%s Time=%s\n' "$restore_rc" "$(date -Is)" > "$evidence/power_write_$label.late_restore"
        fi
        printf 'WriteExit=%s\nFinished=%s\n' "$writer_rc" "$(date -Is)" > "$result"
        exit "$writer_rc"
    ) </dev/null >/dev/null 2>&1 &
    writer=$!
    for ((seconds=1; seconds<=POWER_WRITE_TIMEOUT; seconds++)); do
        if [[ -f "$result" ]]; then
            wait "$writer" 2>/dev/null || :
            cat "$result" >> "$evidence/power_write_$label.status"
            if grep -qx 'WriteExit=0' "$result"; then
                # The vendor driver acknowledges the request before delayed
                # work changes slot power. Verify hardware state separately.
                deadline=$((SECONDS + POWER_STATE_TIMEOUT))
                while (( SECONDS < deadline )); do
                    actual=$(cat "$path") || break
                    if [[ "$actual" == "$value" ]]; then
                        printf 'VerifiedPower=%s Time=%s\n' "$actual" "$(date -Is)" >> "$evidence/power_write_$label.status"
                        return 0
                    fi
                    sleep 0.2
                done
                POWER_CONTROL_ERROR="Slot_power_state_timeout_$label"
                printf 'StateExit=TIMEOUT Requested=%s Actual=%s Time=%s\n' "$value" "$actual" "$(date -Is)" >> "$evidence/power_write_$label.status"
                touch "$OUTPUT_DIR/power_control_timeout.flag"
                log_run "FAIL: slot power request returned but power did not become $value within $POWER_STATE_TIMEOUT seconds"
                return 124
            fi
            POWER_CONTROL_ERROR="Slot_power_write_failed_$label"
            return 1
        fi
        if (( seconds == POWER_WRITE_TIMEOUT - 1 )) && [[ "$value" == 0 ]]; then
            printf 'CANCEL_IF_WRITE_COMPLETES\n' > "$cancel"
        fi
        sleep 1
    done
    printf 'WriteExit=TIMEOUT WriterPID=%s Path=%s Value=%s Time=%s\n' "$writer" "$path" "$value" "$(date -Is)" >> "$evidence/power_write_$label.status"
    touch "$OUTPUT_DIR/power_control_timeout.flag"
    POWER_CONTROL_ERROR="Slot_power_write_timeout_$label"
    log_run "FAIL: slot power write timed out after $POWER_WRITE_TIMEOUT seconds; writer PID=$writer; no retry issued"
    return 124
}

# Preserve the driver's initialization policy. Flipping this bool at runtime
# does not create a polling thread, but suppresses irq_wake_thread() requests.
if [[ "$OPERATION" == powercycle || "$MODE" == notified ]]; then
    if [[ -r "$PCIEHP_POLL_PATH" ]]; then
        current_pciehp_poll=$(cat "$PCIEHP_POLL_PATH")
        pciehp_threads=$(ps -e -o comm= | grep -E 'pciehp_poll|irq/.*-pciehp' || true)
        printf 'PollMode=%s\nThreads:\n%s\n' "$current_pciehp_poll" "$pciehp_threads" > "$OUTPUT_DIR/pciehp_policy.txt"
        log_run "Using existing pciehp_poll_mode=$current_pciehp_poll without changing it"
        if [[ "$current_pciehp_poll" == Y || "$current_pciehp_poll" == 1 ]]; then
            if ! grep -q pciehp_poll <<< "$pciehp_threads"; then
                log_run "FAIL: polling is selected but no pciehp polling thread exists; driver initialization mode is inconsistent"
                exit 2
            fi
        fi
    fi
fi

# All shared power helpers must exist before the user-space dispatcher runs.
if [[ "$MODE" == userspace ]]; then
    source "$SCRIPT_DIR/nvme_hotplug_userspace.sh" || exit 2
    run_userspace_suite
    exit $?
fi

# 5. 扫描被测设备
# ==============================================================================
log_run "=== NVMe Hotplug Unified Test v3.5.3 ==="
{
    uname -a
    cat /proc/cmdline
    "$TOOL_NVME" version
    "$TOOL_SMARTCTL" --version
    "$TOOL_LSPCI" -tv
    "$TOOL_IPMITOOL" mc info
} > "$OUTPUT_DIR/environment.txt" 2>&1
log_run "Mode: $MODE | IO: $IO_MODE | Speed: $SPEED | Loops: $LOOPS"
log_run "Output: $OUTPUT_DIR"

declare -a TEST_DEVS
declare -a TEST_SNS
declare -a TEST_MODELS
declare -a TEST_BDFS
declare -a TEST_SLOTS
declare -a TEST_SLOT_POWERS

IFS=',' read -ra DEV_ARR <<< "$DEVICES"
for d in "${DEV_ARR[@]}"; do
    [[ "$d" =~ ^nvme[0-9]+n[0-9]+$ && -b "/dev/$d" ]] || { log_run "Invalid namespace: $d"; exit 2; }
    [[ " ${TEST_DEVS[*]} " != *" /dev/$d "* ]] || { log_run "Duplicate namespace: $d"; exit 2; }
    TEST_DEVS+=("/dev/$d")
done

TOTAL_DEVS=${#TEST_DEVS[@]}
(( TOTAL_DEVS > 0 )) || { log_run "No test devices selected"; exit 2; }
log_run "Total test devices: $TOTAL_DEVS"

for ((i=0; i<TOTAL_DEVS; i++)); do
    dev="${TEST_DEVS[$i]}"
    info=$(get_device_info "$dev")
    sn=$(echo "$info" | cut -d'|' -f1)
    model=$(echo "$info" | cut -d'|' -f2)
    bdf=$(echo "$info" | cut -d'|' -f3)
    slot=$(echo "$info" | cut -d'|' -f4)

    [[ -n "$sn" && "$bdf" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]$ ]] || { log_run "Missing SN/BDF for $dev"; exit 1; }
    for existing_sn in "${TEST_SNS[@]}"; do
        [[ "$sn" != "$existing_sn" ]] || { log_run "Ambiguous duplicate SN: $sn"; exit 1; }
    done
    TEST_SNS[$i]="$sn"
    TEST_MODELS[$i]="$model"
    TEST_BDFS[$i]="$bdf"
    TEST_SLOTS[$i]="$slot"

    if [[ "$MODE" == "notified" || "$OPERATION" == powercycle ]]; then
        sp=$(find_slot_power "$bdf")
        if [[ "$sp" == "ERROR_NOT_FOUND" ]]; then
            log_run "ERROR: Slot power path not found for $dev (BDF=$bdf)"
            log_run "       Notified mode requires slot power control."
            exit 1
        fi
        TEST_SLOT_POWERS[$i]="$sp"
    else
        TEST_SLOT_POWERS[$i]="N/A"
    fi

    log_run "  Device[$i]: $dev | Model: $model | SN: $sn | Slot: $slot | BDF: $bdf"
    if [[ "$MODE" == "notified" ]]; then
        log_run "           Slot Power: ${TEST_SLOT_POWERS[$i]}"
    fi
done

# Capture the complete installed NVMe population, independently of test selection.
BASELINE_SNS=()
for inventory_dev in /dev/nvme*n[0-9]*; do
    [[ -b "$inventory_dev" && "${inventory_dev##*/}" =~ ^nvme[0-9]+n[0-9]+$ ]] || continue
    inventory_sn=$($TOOL_LSBLK -dn -o SERIAL "$inventory_dev")
    [[ -n "$inventory_sn" ]] && BASELINE_SNS+=("$inventory_sn")
    printf '%s|%s|%s\n' "$inventory_dev" "$inventory_sn" "$(get_bdf "${inventory_dev##*/}")" >> "$OUTPUT_DIR/initial_nvme_inventory.txt"
done

# ==============================================================================
# 6. 跟踪结果 (declare -A)
# ==============================================================================
declare -A RESULT_LINK
declare -A RESULT_MD5
declare -A RESULT_SMART
declare -A RESULT_OVERALL

generate_summary() {
# 统计
TOTAL_TESTS=0
TOTAL_PASS=0
TOTAL_FAIL=0

for key in "${!RESULT_OVERALL[@]}"; do
    ((TOTAL_TESTS++))
    if [[ "${RESULT_OVERALL[$key]}" == "PASS" ]]; then
        ((TOTAL_PASS++))
    else
        ((TOTAL_FAIL++))
    fi
done

SUMMARY_TMP=$(mktemp)
{
    echo "========================================================="
    echo " RESULT SUMMARY"
    echo "========================================================="
    echo "Test Mode:    ${MODE} / ${IO_MODE} IO / ${SPEED} plug"
    echo "Execution method: $RESULT_METHOD"
    echo "Loops per device: $LOOPS"
    echo "Expected cycles: $((TOTAL_DEVS * LOOPS))"
    echo "Attempted cycles: $TOTAL_TESTS"
    echo "Not attempted: $((TOTAL_DEVS * LOOPS - TOTAL_TESTS))"
    echo "PASS: $TOTAL_PASS"
    echo "FAIL:         $TOTAL_FAIL"
    echo ""

    echo "Per-Device Breakdown:"
    for ((i=0; i<TOTAL_DEVS; i++)); do
        dev_pass=0
        dev_fail=0
        for key in "${!RESULT_OVERALL[@]}"; do
            if [[ "$key" == ${i}_* ]]; then
                if [[ "${RESULT_OVERALL[$key]}" == "PASS" ]]; then
                    ((dev_pass++))
                else
                    ((dev_fail++))
                fi
            fi
        done
        echo "  ${TEST_DEVS[$i]} (${TEST_MODELS[$i]} / ${TEST_SNS[$i]}): PASS=$dev_pass FAIL=$dev_fail"
    done

    echo ""
    echo "Link comparisons requiring attention:"
    for key in "${!RESULT_LINK[@]}"; do
        if [[ "${RESULT_LINK[$key]}" != "PASS" ]]; then
            echo "  $key: ${RESULT_LINK[$key]}"
        fi
    done

    echo ""
    echo "MD5 Check Failures:"
    for key in "${!RESULT_MD5[@]}"; do
        if [[ "${RESULT_MD5[$key]}" != "PASS" ]]; then
            echo "  $key: ${RESULT_MD5[$key]}"
        fi
    done

    echo ""
    echo "SMART Check Failures:"
    for key in "${!RESULT_SMART[@]}"; do
        if [[ "${RESULT_SMART[$key]}" != "PASS" ]]; then
            echo "  $key: ${RESULT_SMART[$key]}"
        fi
    done

    echo ""
    echo "Full CSV Report: $CSV_FILE"
    echo "Full Run Log:    $RUN_LOG"
    echo ""
} > "$SUMMARY_TMP"

# 写入 summary log 并输出到终端
cat "$SUMMARY_TMP" | tee "$OUTPUT_DIR/final_summary.txt"
rm -f "$SUMMARY_TMP"
SUMMARY_WRITTEN=true

}

# ==============================================================================
# 7. 单盘单次测试函数
# ==============================================================================
run_single_test() {
    local dev_idx=$1
    local loop=$2

    local dev
    dev=$(find_dev_by_sn "${TEST_SNS[$dev_idx]}") || { log_run "Target SN missing: ${TEST_SNS[$dev_idx]}"; return 1; }
    TEST_DEVS[$dev_idx]="$dev"
    local sn="${TEST_SNS[$dev_idx]}"
    local model="${TEST_MODELS[$dev_idx]}"
    local bdf=$(get_bdf "${dev##*/}")
    local slot=$(get_physical_slot "$bdf")
    [[ "$bdf" =~ ^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]$ ]] || { log_run "Cannot resolve target BDF: $sn"; return 1; }
    TEST_BDFS[$dev_idx]="$bdf"
    TEST_SLOTS[$dev_idx]="$slot"
    local slot_power="${TEST_SLOT_POWERS[$dev_idx]}"
    if [[ "$MODE" == notified || "$OPERATION" == powercycle ]]; then
        slot_power=$(find_slot_power "$bdf") || { log_run "Slot power path unavailable for $sn/$bdf"; return 1; }
    fi

    local dev_name="${dev##*/}"
    local safe_sn=${sn//[^a-zA-Z0-9_.-]/_}
    local loop_dir="${OUTPUT_DIR}/Drive_${model}_${safe_sn}/Loop_${loop}"
    mkdir -p "$loop_dir" || return 1
    ACTIVE_LOOP_DIR="$loop_dir"

    log_run ""
    log_run "========================================================================="
    log_run " LOOP $loop / $LOOPS | Device: $dev | Model: $model | SN: $sn"
    log_run "========================================================================="

    printf "SN=%s\nBDF=%s\nSlot=%s\nCycle=%s/%s\nStarted=%s\n" "$sn" "$bdf" "$slot" "$loop" "$LOOPS" "$(date -Is)" > "$loop_dir/identity.txt"

    printf "ExecutionMethod=%s\nCase=%s\n" "$RESULT_METHOD" "$CASE_ID" >> "$loop_dir/identity.txt"
    local evidence_ok=true
    # --- 7.1 初始状态收集 ---
    log_run "[Step 1] Collecting initial state..."
    capture_smart "$dev" "${loop_dir}/01_initial_smart.txt" || evidence_ok=false
    $TOOL_LSPCI -s "$bdf" -vvvxxx > "${loop_dir}/01_initial_lspci.txt" 2>&1 || evidence_ok=false
    local initial_link=$(check_link "$bdf")
    local initial_speed=$(echo "$initial_link" | cut -d'|' -f2)
    local initial_width=$(echo "$initial_link" | cut -d'|' -f3)
    [[ "$initial_speed" != N/A && "$initial_width" != N/A ]] || evidence_ok=false
    dmesg -c > "${loop_dir}/01_dmesg_cleared.txt" 2>&1 || evidence_ok=false
    $TOOL_IPMITOOL sel elist > "${loop_dir}/01_bmc_sel_initial.txt" 2>&1 || evidence_ok=false
    fdisk -l > "${loop_dir}/01_fdisk_all.txt" 2>&1 || evidence_ok=false
    $TOOL_NVME smart-log "$dev" > "$loop_dir/01_nvme_smart.txt" 2>&1 || evidence_ok=false
    $TOOL_NVME error-log "$dev" > "$loop_dir/01_nvme_error.txt" 2>&1 || evidence_ok=false

    if [[ "$MODE" == notified ]]; then
        confirm_field "Initial state: verify normal Active/Fault LEDs and correct BMC drive information for SN=$sn slot=$slot" "$loop_dir/field_observations.txt" || return 1
    fi

    if [[ -n "$FDM_COLLECTOR" ]]; then
        "$FDM_COLLECTOR" > "$loop_dir/01_bmc_fdm.txt" 2>&1 || evidence_ok=false
    elif [[ "$MODE" == violent && "$IO_MODE" == without && "$SPEED" == slow ]]; then
        echo 'FDM collector not configured; SEL is collected separately.' > "$loop_dir/fdm_status.txt"
    fi

    # --- 7.2 分区准备 & 写测试数据 ---
    log_run "[Step 2] Preparing partition and test data..."
    umount "${dev}"* 2>/dev/null
    $TOOL_WIPEFS -a "$dev" > "$loop_dir/02_partition.log" 2>&1 || return 1
    $TOOL_PARTED -s "$dev" mklabel gpt >> "$loop_dir/02_partition.log" 2>&1 || return 1
    $TOOL_PARTED -s "$dev" mkpart primary ext4 0% 10GB >> "$loop_dir/02_partition.log" 2>&1 || return 1
    $TOOL_PARTED -s "$dev" mkpart primary ext4 10GB 100% >> "$loop_dir/02_partition.log" 2>&1 || return 1
    udevadm settle --timeout=30 || return 1
    local p1="${dev}p1" p2="${dev}p2" partition_wait=0
    until [[ -b "$p1" && -b "$p2" ]]; do
        sleep 1
        ((partition_wait++))
        if (( partition_wait >= 30 )); then
            log_run "Partition nodes did not appear: $p1 $p2"
            return 1
        fi
    done

    $TOOL_MKFS -F -q "$p1" >> "$loop_dir/02_partition.log" 2>&1 || return 1
    mount "$p1" "$MOUNT_POINT" 2>> "$loop_dir/mount_error.log" || return 1
    dd if=/dev/urandom of="${MOUNT_POINT}/test.bin" bs=1M count=1000 status=none || return 1
    local md5_pre=$($TOOL_MD5SUM "${MOUNT_POINT}/test.bin" | awk '{print $1}')
    [[ "$md5_pre" =~ ^[0-9a-f]{32}$ ]] || return 1
    echo "$md5_pre" > "${loop_dir}/02_md5_pre.txt"
    printf "%s  test.bin\n" "$md5_pre" > "$MOUNT_POINT/test.bin.md5" || return 1
    sync || return 1
    log_run "  MD5 (pre-pull): $md5_pre"

    umount "$MOUNT_POINT" || return 1

    # --- 7.3 拔盘前状态 ---
    capture_smart "$dev" "${loop_dir}/03_before_pull_smart.txt" || evidence_ok=false

    # --- 7.4 Start the case-specific target and neighbor workloads ---
    local target_fio_pid=""
    if [[ "$IO_MODE" == with ]]; then
        start_bg_io "$dev" "$loop_dir" || return 1
        local -a target_args
        local target_size=100%
        if [[ "$MODE" == violent ]]; then
            # R061: sequential mixed I/O, 50% read and 50% write on partition 2.
            target_args=(--filename="$p2" --rw=rw --rwmixread=50)
        else
            # R064 specifies the filesystem sequential-write fio command.
            "$TOOL_MKFS" -F -q "$p2" >> "$loop_dir/02_partition.log" 2>&1 || return 1
            mkdir -p "${MOUNT_POINT}_p2" || return 1
            mount "$p2" "${MOUNT_POINT}_p2" 2>> "$loop_dir/mount_error.log" || return 1
            # Empty directories have no file size for fio's --size=100%.
            # Reserve metadata headroom and avoid preallocating a multi-TB file.
            local avail_blocks fs_block_size
            read -r avail_blocks fs_block_size < <(stat -f -c '%a %S' "${MOUNT_POINT}_p2") || return 1
            [[ "$avail_blocks" =~ ^[0-9]+$ && "$fs_block_size" =~ ^[0-9]+$ ]] || return 1
            target_size=$(( (avail_blocks * fs_block_size - 16 * 1024 * 1024) / 1048576 * 1048576 ))
            (( target_size >= 1048576 )) || { CYCLE_ERROR=Insufficient_IO_File_Space; return 1; }
            printf 'Directory=%s\nFileSizeBytes=%s\n' "${MOUNT_POINT}_p2" "$target_size" > "$loop_dir/fio_target_layout.txt"
            target_args=(--directory="${MOUNT_POINT}_p2" --rw=write --fallocate=none)
        fi
        "$TOOL_FIO" --name="target_${dev_name}" --ioengine=libaio --size="$target_size" \
            --direct=1 "${target_args[@]}" --bs=1024k --numjobs=1 --iodepth=32 \
            --time_based --runtime=86400 --group_reporting --output-format=json \
            --output="$loop_dir/fio_target.json" > "$loop_dir/fio_target.stdout" 2> "$loop_dir/fio_target.stderr" &
        target_fio_pid=$!
        TARGET_FIO_PID=$target_fio_pid
        wait_io_progress "$target_fio_pid" "$p2" "$loop_dir/io_ready.txt" || return 1
    fi

    # Logical unload and physical removal are separate observations.
    local wait_cnt=0
    if [[ "$MODE" == notified || "$OPERATION" == powercycle ]]; then
        log_run "Sending Power OFF via slot: $slot_power"
        if [[ "$OPERATION" == powercycle ]]; then POWER_OFF_PATH="$slot_power"; fi
        if ! slot_power_write 0 "$slot_power" "$loop_dir" poweroff; then
            POWER_OFF_PATH=""
            return 1
        fi
        while find_dev_by_sn "$sn" >/dev/null; do
            sleep 0.5
            ((wait_cnt++))
            if (( wait_cnt > 120 )); then
                log_run "TIMEOUT: logical unload did not remove SN=$sn"
                return 1
            fi
        done
        confirm_field "Verify removal-permitted LEDs for SN=$sn slot=$slot BEFORE pulling" "$loop_dir/field_observations.txt" || return 1
    fi

    echo "ACTION: PULL DRIVE NOW | Device=$dev SN=$sn Slot=$slot Cycle=$loop/$LOOPS"
    if [[ "$OPERATION" == powercycle ]]; then
        printf "%s|powercycle|slot=%s|state=off\n" "$(date -Is)" "$slot_power" >> "$loop_dir/power_actions.txt"
    elif [[ "$MODE" == notified ]]; then
        confirm_field "Physically pull SN=$sn slot=$slot and immediately enter y; record BMC absence separately during the removal window" "$loop_dir/field_observations.txt" || return 1
    else
        while find_dev_by_sn "$sn" >/dev/null; do
            sleep 0.5
            ((wait_cnt++))
            if (( wait_cnt > 120 )); then
                log_run "TIMEOUT: physical pull did not remove SN=$sn"
                return 1
            fi
        done
    fi
    log_run "  Device removed. (waited ${wait_cnt} half-seconds)"
    printf "Removed=%s\n" "$(date -Is)" >> "$loop_dir/identity.txt"

    # Signal target fio now; do not let cleanup delay the physical reinsertion prompt.
    if [[ -n "$target_fio_pid" ]]; then
        kill -INT "$target_fio_pid" 2>/dev/null || :
    fi
    log_run "Waiting ${WAIT_AFTER_PULL}s after physical removal"
    sleep "$WAIT_AFTER_PULL"

    # --- 7.7 插入 ---
    echo ""
    echo "  **************************************************"
    echo "  ***  ACTION: INSERT DRIVE NOW                  ***"
    echo "  ***  SN: $sn | Slot: $slot | Cycle: $loop/$LOOPS  ***"
    echo "  **************************************************"
    echo ""

    if [[ "$OPERATION" == powercycle ]]; then
        if [[ "$(cat "$slot_power")" != 0 ]]; then
            POWER_CONTROL_ERROR="Slot_power_reenabled_before_insert"
            log_run "FAIL: slot became powered on during the requested off interval"
            return 1
        fi
        if ! slot_power_write 1 "$slot_power" "$loop_dir" poweron; then
            POWER_OFF_PATH=""
            return 1
        fi
        POWER_OFF_PATH=""
        printf "%s|powercycle|slot=%s|state=on\n" "$(date -Is)" "$slot_power" >> "$loop_dir/power_actions.txt"
    fi

    # Physical reinsertion restores slot power. Do not write power=1 here:
    # the case permits that only when the drive was unloaded but never pulled.
    if [[ -n "$target_fio_pid" ]]; then
        stop_owned_fio "$target_fio_pid" "$loop_dir/fio_target_exit.txt" || return 1
        TARGET_FIO_PID=""
        if [[ "$MODE" == notified ]]; then
            if mountpoint -q "${MOUNT_POINT}_p2"; then
                timeout 10 umount "${MOUNT_POINT}_p2" 2>> "$loop_dir/mount_error.log" || return 1
            fi
            rmdir "${MOUNT_POINT}_p2" 2>/dev/null || :
        fi
    fi

    local new_dev=""
    local retry=0
    local max_retry=3

    while [[ $retry -lt $max_retry ]]; do
        # 等待设备出现
        local find_cnt=0
        while [[ -z "$new_dev" ]]; do
            sleep 2
            new_dev=$(find_dev_by_sn "$sn")
            ((find_cnt++))
            if [[ $find_cnt -gt 30 ]]; then
                log_run "  Attempt $((retry+1)): Device not found after 60s"
                break
            fi
        done

        [[ -n "$new_dev" ]] && break
        ((retry++))
        # 重试: 仅 rescan (不 echo 0)
        if [[ $retry -lt $max_retry ]]; then
            log_run "  Retry: rescan only"
            echo 1 > /sys/bus/pci/rescan 2>/dev/null
            sleep 5
        fi
    done

    if [[ -z "$new_dev" ]]; then
        log_run "  FAIL: Device did not reappear after $max_retry attempts!"
        CYCLE_ERROR=Device_Not_Found
        kill_all_fio
        return 1
    fi

    log_run "  Device reappeared as: $new_dev (rescan retries=$retry)"
    printf "Detected=%s\n" "$(date -Is)" >> "$loop_dir/identity.txt"
    sleep $WAIT_AFTER_INSERT
    udevadm settle --timeout=30 || evidence_ok=false

    # Neighbor I/O must span removal and reinsertion; preserve and inspect its results.
    if [[ "$IO_MODE" == with ]]; then
        finish_bg_io "$loop_dir"
    fi

    # --- 7.10 校验 Link ---
    local new_name="${new_dev##*/}"
    local new_bdf=$(get_bdf "$new_name")
    local new_slot=$(get_physical_slot "$new_bdf")
    printf "ReinsertedDevice=%s\nReinsertedBDF=%s\nReinsertedSlot=%s\n" "$new_dev" "$new_bdf" "$new_slot" >> "$loop_dir/identity.txt"
    local link_result=$(check_link "$new_bdf")
    local link_status=$(echo "$link_result" | cut -d'|' -f1)
    local link_speed=$(echo "$link_result" | cut -d'|' -f2)
    local link_width=$(echo "$link_result" | cut -d'|' -f3)

    $TOOL_LSPCI -s "$new_bdf" -vvvxxx > "${loop_dir}/04_after_insert_lspci.txt" 2>&1 || evidence_ok=false
    if [[ "$link_status" == RECORDED && "$initial_speed" != N/A && "$initial_width" != N/A ]]; then
        if [[ "$link_speed" == "$initial_speed" && "$link_width" == "$initial_width" ]]; then
            link_status=PASS
        else
            link_status=FAIL
        fi
    fi
    log_run "  Link: $link_status (Speed=$link_speed, Width=$link_width; baseline=$initial_speed/$initial_width)"
    RESULT_LINK["${dev_idx}_${loop}"]="$link_status"

    # --- 7.11 校验 MD5 ---
    local md5_status="FAIL"
    local new_p1="${new_dev}p1"
    [[ -b "$new_p1" ]] || { log_run "Partition missing after reinsertion: $new_p1"; return 1; }

    local md5_mounted=false
    if mount "$new_p1" "$MOUNT_POINT" 2>> "${loop_dir}/mount_error.log"; then
        md5_mounted=true
    fi
    if $md5_mounted && [[ -f "${MOUNT_POINT}/test.bin" ]]; then
        local md5_post=$($TOOL_MD5SUM "${MOUNT_POINT}/test.bin" | awk '{print $1}')
        echo "$md5_post" > "${loop_dir}/05_md5_post.txt"
        if [[ "$md5_post" =~ ^[0-9a-f]{32}$ && "$md5_pre" == "$md5_post" ]]; then
            md5_status="PASS"
            log_run "  MD5: MATCH"
        else
            log_run "  MD5: MISMATCH (pre=$md5_pre post=$md5_post)"
        fi
    else
        log_run "  MD5: FILE MISSING (mount failed or data lost)"
    fi
    if $md5_mounted; then
        umount "$MOUNT_POINT" 2>> "$loop_dir/mount_error.log" || return 1
    fi
    RESULT_MD5["${dev_idx}_${loop}"]="$md5_status"

    # --- 7.12 校验 SMART ---
    local smart_status=$(check_smart "$new_dev" "${loop_dir}/05_after_insert_smart.txt")
    log_run "  SMART: $smart_status"
    RESULT_SMART["${dev_idx}_${loop}"]="$smart_status"

    # --- 7.13 收集后日志 (全盘状态) ---
    dmesg > "${loop_dir}/06_dmesg_after.log" || evidence_ok=false
    $TOOL_NVME smart-log "$new_dev" > "$loop_dir/05_nvme_smart.txt" 2>&1 || evidence_ok=false
    $TOOL_NVME error-log "$new_dev" > "$loop_dir/05_nvme_error.txt" 2>&1 || evidence_ok=false
    grep -Ei "(nvme|pcie|aer).*(error|fault|failed|fatal)|(^|[^a-z])(panic|oops)([^a-z]|$)" "$loop_dir/06_dmesg_after.log" > "$loop_dir/06_os_error_candidates.log" || :

    # 全盘 fdisk -l
    log_run "  Collecting fdisk -l (all drives)..."
    fdisk -l > "${loop_dir}/06_fdisk_all.log" 2>&1 || evidence_ok=false

    # 全盘 SMART 检查 (检查邻居盘是否有异常)
    log_run "  Collecting SMART for all NVMe drives..."
    local all_smart_ok=true
    for nd in /dev/nvme*n[0-9]*; do
        [[ -b "$nd" && "${nd##*/}" =~ ^nvme[0-9]+n[0-9]+$ ]] || continue
        local nd_name="${nd##*/}"
        capture_smart "$nd" "${loop_dir}/06_smart_${nd_name}.txt" || evidence_ok=false
        local nd_crit=$(grep -i "Critical Warning" "${loop_dir}/06_smart_${nd_name}.txt" | awk '{print $NF}')
        if [[ -n "$nd_crit" && "$nd_crit" != "0" && "$nd_crit" != "0x00" ]]; then
            log_run "  WARNING: $nd SMART Critical Warning = $nd_crit"
            all_smart_ok=false
        fi
    done
    if $all_smart_ok; then
        log_run "  No nonzero Critical Warning observed; inspect saved SMART output for read failures and other counters"
    fi

    # BMC SEL
    $TOOL_IPMITOOL sel elist > "${loop_dir}/06_bmc_sel_after.log" 2>&1 || evidence_ok=false

    if [[ -n "$FDM_COLLECTOR" ]]; then
        "$FDM_COLLECTOR" > "$loop_dir/06_bmc_fdm.txt" 2>&1 || evidence_ok=false
    fi

    # 邻居盘 IO 检查 (仅带IO模式)
    local neighbor_io_ok=true
    if [[ "$IO_MODE" == with ]] && ! $BG_IO_OK; then neighbor_io_ok=false; fi
    if [[ "$IO_MODE" == "with" ]]; then
        log_run "  Checking neighbor drive IO status..."
        for ((j=0; j<TOTAL_DEVS; j++)); do
            if [[ $j -eq $dev_idx ]]; then continue; fi
            local n_sn="${TEST_SNS[$j]}"
            local n_dev=$(find_dev_by_sn "$n_sn")
            if [[ -z "$n_dev" ]]; then
                log_run "  FAIL: Neighbor drive $n_sn NOT FOUND after insert!"
                neighbor_io_ok=false
            elif [[ ! -b "$n_dev" ]]; then
                log_run "  FAIL: Neighbor drive $n_dev not accessible!"
                neighbor_io_ok=false
            fi
        done
        if $neighbor_io_ok; then
            log_run "  Neighbor drives: all present and accessible"
        fi
    fi

    # Verify all initially present drives, including non-target drives in no-IO mode.
    local population_ok=true
    : > "$loop_dir/06_all_drive_presence.txt"
    for inventory_sn in "${BASELINE_SNS[@]}"; do
        local inventory_now
        if inventory_now=$(find_dev_by_sn "$inventory_sn"); then
            printf '%s|%s|PRESENT\n' "$inventory_sn" "$inventory_now" >> "$loop_dir/06_all_drive_presence.txt"
        else
            printf '%s|MISSING\n' "$inventory_sn" >> "$loop_dir/06_all_drive_presence.txt"
            population_ok=false
        fi
    done

    diff -u "$loop_dir/01_nvme_smart.txt" "$loop_dir/05_nvme_smart.txt" > "$loop_dir/06_smart_delta.diff" || :
    diff -u "$loop_dir/01_nvme_error.txt" "$loop_dir/05_nvme_error.txt" > "$loop_dir/06_error_delta.diff" || :

    if [[ "$MODE" == notified ]]; then
        confirm_field "Confirm BMC drive information restored and normal LEDs for SN=$sn slot=$new_slot after reinsertion" "$loop_dir/field_observations.txt" || return 1
    fi

    # --- 7.14 汇总结果 ---
    local overall="PASS"
    local details=""
    if [[ "$slot" != N/A && "$new_slot" != N/A && "$slot" != "$new_slot" ]]; then
        overall=FAIL; details="Reinserted_Into_Different_Slot"
    fi
    if [[ "$link_status" != "PASS" && "$link_status" != "RECORDED" ]]; then
        overall="FAIL"
        details="Link_Degraded(${link_speed}/${link_width})"
    fi
    if [[ "$md5_status" != "PASS" ]]; then
        overall="FAIL"
        details="${details};MD5_Fail"
    fi
    if [[ "$smart_status" == "FAIL" ]]; then
        overall="FAIL"
        details="${details};SMART_Critical_Warning"
    elif [[ "$smart_status" == "NOT_CHECKED" ]]; then
        overall="FAIL"
        details="${details};SMART_Read_Unavailable"
    fi
    if ! $all_smart_ok; then
        overall="FAIL"
        details="${details};Neighbor_SMART_Fail"
    fi
    if ! $neighbor_io_ok; then
        overall="FAIL"
        details="${details};Neighbor_IO_Fail"
    fi
    if ! $population_ok; then overall=FAIL; details="${details};Drive_Missing"; fi
    if ! $evidence_ok; then overall=FAIL; details="${details};Evidence_Collection_Failed"; fi
    [[ -n "$details" ]] || details="None"

    log_run "  OVERALL: $overall (Details: $details)"
    log_summary "SN=$sn Slot=$slot BDF=$new_bdf Cycle=$loop/$LOOPS $overall $details"
    RESULT_OVERALL["${dev_idx}_${loop}"]="$overall"
    printf "Finished=%s\nAutomaticResult=%s\n" "$(date -Is)" "$overall" >> "$loop_dir/identity.txt"

    echo "$loop,$dev_name,$slot,$new_bdf,$sn,$model,${MODE}_${IO_MODE}IO_${SPEED},$overall,$link_speed,$link_width,$md5_status,$smart_status,$details,$RESULT_METHOD,kernel" >> "$CSV_FILE"

    # Keep the verified file and partition layout for inspection.

    # 失败时短暂暂停
    if [[ "$overall" == "FAIL" ]]; then
        log_run "  Pausing 5s due to failure..."
        sleep 5
    fi

    # 更新设备引用 (设备名可能改变)
    TEST_DEVS[$dev_idx]="$new_dev"
    TEST_BDFS[$dev_idx]="$new_bdf"
    TEST_SLOTS[$dev_idx]="$new_slot"

    if [[ "$MODE" == "notified" ]]; then
        local new_sp=$(find_slot_power "$new_bdf")
        TEST_SLOT_POWERS[$dev_idx]="${new_sp:-ERROR_NOT_FOUND}"

    fi

    return 0
}

# ==============================================================================
# 8. 主循环
# ==============================================================================
log_run ""
log_run "========================================================="
log_run " STARTING TEST LOOPS"
log_run "========================================================="

# 清空初始日志
dmesg -c > "${OUTPUT_DIR}/initial_dmesg.log" 2>&1
$TOOL_IPMITOOL sel elist > "${OUTPUT_DIR}/initial_bmc_sel.log" 2>&1
$TOOL_IPMITOOL sel clear > "${OUTPUT_DIR}/initial_sel_clear.log" 2>&1
fdisk -l > "${OUTPUT_DIR}/initial_fdisk_all.log" 2>&1

# Trap 清理
trap 'kill_all_fio; log_run "Interrupted by user."; exit 130' INT TERM

for ((loop=1; loop<=LOOPS; loop++)); do
    for ((TARGET_IDX=0; TARGET_IDX<TOTAL_DEVS; TARGET_IDX++)); do
        ACTIVE_LOOP_DIR=""
        CYCLE_ERROR=""
        POWER_CONTROL_ERROR=""
        if ! run_single_test "$TARGET_IDX" "$loop"; then
            RESULT_OVERALL["${TARGET_IDX}_${loop}"]="FAIL"
            failure_reason=${CYCLE_ERROR:-${POWER_CONTROL_ERROR:-Execution_incomplete}}
            log_run "Cycle failed/incomplete: SN=${TEST_SNS[$TARGET_IDX]} cycle=$loop"
            log_summary "SN=${TEST_SNS[$TARGET_IDX]} Slot=${TEST_SLOTS[$TARGET_IDX]} Cycle=$loop/$LOOPS FAIL $failure_reason"
            if [[ -n "${ACTIVE_LOOP_DIR:-}" && -d "$ACTIVE_LOOP_DIR" ]]; then
                printf "Finished=%s\nAutomaticResult=FAIL\nReason=%s\n" "$(date -Is)" "$failure_reason" >> "$ACTIVE_LOOP_DIR/identity.txt"
            fi
            echo "$loop,${TEST_DEVS[$TARGET_IDX]},${TEST_SLOTS[$TARGET_IDX]},${TEST_BDFS[$TARGET_IDX]},${TEST_SNS[$TARGET_IDX]},${TEST_MODELS[$TARGET_IDX]},${MODE}_${IO_MODE}IO_${SPEED},FAIL,N/A,N/A,N/A,N/A,$failure_reason,$RESULT_METHOD,kernel" >> "$CSV_FILE"
            kill_all_fio
            exit 1
        fi
    done
done

# Trap 清理
trap - INT TERM

# ==============================================================================
# 9. 清理
# ==============================================================================
kill_all_fio
rmdir "$MOUNT_POINT" 2>/dev/null
dmesg > "${OUTPUT_DIR}/final_dmesg.log"

# ==============================================================================
# 10. 生成汇总报告
# ==============================================================================
log_run ""
log_run "========================================================="
log_run " TEST COMPLETE - Generating Summary"
log_run "========================================================="


# ==============================================================================
# 11. 退出
# ==============================================================================
generate_summary
if [[ $TOTAL_FAIL -eq 0 ]]; then
    log_run "Execution complete: $TOTAL_TESTS / $((TOTAL_DEVS * LOOPS)) cycles. See per-cycle logs for OS/BMC/SMART evidence."
    exit 0
else
    log_run "COMPLETED WITH $TOTAL_FAIL FAILURE(S)."
    exit 1
fi
