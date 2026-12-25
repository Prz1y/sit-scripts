#!/usr/bin/env bash
# ==============================================================================
# Script: sata_sas_hotplug_test.sh
# Purpose: Adapted from nvme_hotplug_unified_v2.sh (v3.5.3) for SATA/SAS SSD
#          hotplug test cases:
#            - noio (R048): SATA_SAS：热插拔测试（Linux系统下不带IO测试，慢插）
#            - io   (R049): SATA_SAS：热插拔测试（Linux系统下带IO测试，慢插）
# Target Host Environment (CTC R6250H0 / ctyunos 23.01 / Linkdata 3260-10i):
#   - OS RAID1 VD: /dev/sda (slots 0:2, 0:3) -- strictly protected
#   - Test JBOD SSDs: YMTC YMES0XH05B48ME (slots 0:0, 0:1)
# Version: v1.0.0 | Date: 2026-12-14
# ==============================================================================

set -o pipefail
RUN_COMMAND=(bash "$0" "$@")

# ------------------------------------------------------------------------------
# Defaults
# ------------------------------------------------------------------------------
DRYRUN=false
BATCH=false
CASE_ID=""
IO_MODE=""                 # without | with
DEVICES=""                 # e.g. sdb,sdc
SNS=""                     # e.g. YME8480JACGEEG003H,YME8480JA251430048
AUTO_YMTC=false
LOOPS=30                   # Per-drive hotplug cycles (30 per drive; use 15 for 30 total cross-plugs)
WAIT_AFTER_PULL=30         # >=30s required by spec
WAIT_AFTER_INSERT=10
PULL_TIMEOUT=0             # 0 = wait indefinitely for manual pull
INSERT_TIMEOUT=0           # 0 = wait indefinitely for manual insert
P1_END_MIB=10241           # 1MiB..10241MiB => 10 GiB (10.74 GB >= 10GB)
P2_IO_MODE="xfs"           # xfs | raw
P2_FIO_SIZE="4G"           # Working file size inside XFS p2 so 50/50 seq rw does real SSD reads/writes
EXPECT_SPEED=""            # Optional, e.g. "6.0 Gb/s"; empty => compare vs baseline
PS3_CTRL="auto"            # auto | none | 0 | 1 ...
LOCATE_LED=false
LOCATE_ONCE=false
LOCATE_DONE=false
NEIGHBOR_IO=false
MD5_END_ONLY=false
SKIP_SETUP=false
CLEAR_SEL=true
ALLOW_HDD_UNC=false
OUTPUT_DIR=""
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

usage() {
    cat <<'EOF'
Usage: bash sata_sas_hotplug_test.sh [OPTIONS]

Cases:
  --case <noio|io|R048|R049>  noio/R048 = 不带IO慢插; io/R049 = 带IO慢插
  --io <without|with>         Alternative to --case
  --batch                     Run noio then io sequentially

Target selection (choose one):
  --sns <SN1,SN2,...>         Target serial numbers (recommended; immune to /dev/sdX shifts)
  --devices <dev1,dev2,...>   Target block devices, e.g. sdb,sdc
  --auto-ymtc                 Auto-select >=2 non-OS YMTC SATA SSDs

Test parameters:
  --loops <N>                 Cycles per drive (default: 30; pass 15 for 30 total cross-plugs)
  --wait-pull <SEC>           Dwell seconds after removal (default: 30)
  --wait-insert <SEC>         Settle seconds after reinsertion detection (default: 10)
  --p1-size-mib <MIB>         Partition 1 size in MiB (default: 10240 => >=10GB)
  --p2-io-mode <xfs|raw>      Partition 2 fio target: xfs file (default) or raw partition
  --p2-fio-size <SIZE>        XFS working file size for seq 50/50 rw (default: 4G)
  --expect-speed <SPD>        Expected link speed, e.g. "6.0 Gb/s" (default: match baseline)
  --ps3-ctrl <auto|none|N>    Linkdata ps3cli controller index (default: auto)
  --locate                    Flash locate LED via ps3cli on every cycle before pull prompt
  --locate-once               Flash locate LED ONCE before the test starts (cleared on first pull)
  --pull-timeout <SEC>        Seconds to wait for physical pull (0 = unlimited, default: 0)
  --insert-timeout <SEC>      Seconds to wait for physical insert (0 = unlimited, default: 0)
  --neighbor-io               Also run sequential read fio on other target drives' p2 during IO test
  --md5-end-only              Only verify partition 1 MD5 after all loops complete (default: every loop + end)
  --skip-setup                Reuse existing partitions/files from a prior run
  --no-clear-sel              Preserve existing BMC SEL entries instead of clearing before start
  --allow-hdd-unc             Allow UNC/Media errors (for non-PLP HDD only; SSD forbids this)
  --output <DIR>              Custom output directory
  --dryrun                    Print plan & safety validation without touching disks
  -h, --help                  Show this help

Recommended commands on R6250H0 (2x YMTC 480G JBOD):
  bash sata_sas_hotplug_test.sh --case noio --sns YME8480JACGEEG003H,YME8480JA251430048 --loops 30
  bash sata_sas_hotplug_test.sh --case io   --sns YME8480JACGEEG003H,YME8480JA251430048 --loops 30
  bash sata_sas_hotplug_test.sh --batch     --sns YME8480JACGEEG003H,YME8480JA251430048 --loops 30
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --case|--io|--devices|--sns|--loops|--wait-pull|--wait-insert|--pull-timeout|--insert-timeout|--p1-size-mib|--p2-io-mode|--p2-fio-size|--expect-speed|--ps3-ctrl|--output)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || { echo "ERROR: Missing value for $1" >&2; exit 2; } ;;
    esac
    case "$1" in
        --case)           CASE_ID="$2"; shift 2 ;;
        --io)             IO_MODE="$2"; shift 2 ;;
        --batch)          BATCH=true; shift ;;
        --devices)        DEVICES="$2"; shift 2 ;;
        --sns)            SNS="$2"; shift 2 ;;
        --auto-ymtc)      AUTO_YMTC=true; shift ;;
        --loops)          LOOPS="$2"; shift 2 ;;
        --wait-pull)      WAIT_AFTER_PULL="$2"; shift 2 ;;
        --wait-insert)    WAIT_AFTER_INSERT="$2"; shift 2 ;;
        --pull-timeout)   PULL_TIMEOUT="$2"; shift 2 ;;
        --insert-timeout) INSERT_TIMEOUT="$2"; shift 2 ;;
        --p1-size-mib)    P1_END_MIB="$(( $2 + 1 ))"; shift 2 ;;
        --p2-io-mode)     P2_IO_MODE="$2"; shift 2 ;;
        --p2-fio-size)    P2_FIO_SIZE="$2"; shift 2 ;;
        --expect-speed)   EXPECT_SPEED="$2"; shift 2 ;;
        --ps3-ctrl)       PS3_CTRL="$2"; shift 2 ;;
        --locate)         LOCATE_LED=true; shift ;;
        --locate-once)    LOCATE_ONCE=true; shift ;;
        --neighbor-io)   NEIGHBOR_IO=true; shift ;;
        --md5-end-only)  MD5_END_ONLY=true; shift ;;
        --skip-setup)    SKIP_SETUP=true; shift ;;
        --no-clear-sel)  CLEAR_SEL=false; shift ;;
        --allow-hdd-unc) ALLOW_HDD_UNC=true; shift ;;
        --output)        OUTPUT_DIR="$2"; shift 2 ;;
        --dryrun)        DRYRUN=true; shift ;;
        -h|--help)       usage ;;
        *) echo "ERROR: Unknown option: $1" >&2; exit 2 ;;
    esac
done

if [[ -n "$CASE_ID" ]]; then
    case "$CASE_ID" in
        noio|R048|48) IO_MODE="without"; CASE_ID="R048_noio" ;;
        io|R049|49)   IO_MODE="with";    CASE_ID="R049_io" ;;
        *) echo "ERROR: Unknown --case '$CASE_ID' (expected noio|io|R048|R049)" >&2; exit 2 ;;
    esac
elif [[ "$BATCH" == false && -n "$IO_MODE" ]]; then
    if [[ "$IO_MODE" == "without" ]]; then CASE_ID="R048_noio"; else CASE_ID="R049_io"; fi
fi

if [[ "$BATCH" == false && "$IO_MODE" != "without" && "$IO_MODE" != "with" ]]; then
    echo "ERROR: Specify --case <noio|io> or --io <without|with> or --batch" >&2
    exit 2
fi
[[ "$LOOPS" =~ ^[1-9][0-9]*$ ]] || { echo "ERROR: --loops must be positive integer" >&2; exit 2; }
[[ "$WAIT_AFTER_PULL" =~ ^[1-9][0-9]*$ ]] || { echo "ERROR: --wait-pull must be positive integer" >&2; exit 2; }
[[ "$WAIT_AFTER_INSERT" =~ ^[0-9]+$ ]] || { echo "ERROR: --wait-insert must be non-negative integer" >&2; exit 2; }
[[ "$P2_IO_MODE" == "xfs" || "$P2_IO_MODE" == "raw" ]] || { echo "ERROR: --p2-io-mode must be xfs or raw" >&2; exit 2; }
if (( WAIT_AFTER_PULL < 30 )); then
    echo "WARNING: --wait-pull=$WAIT_AFTER_PULL is below the 30s slow-plug specification." >&2
fi
if [[ -z "$DEVICES" && -z "$SNS" && "$AUTO_YMTC" == false ]]; then
    echo "ERROR: Specify --sns <SN1,SN2>, --devices <sdb,sdc>, or --auto-ymtc" >&2
    exit 2
fi

# ------------------------------------------------------------------------------
# DryRun preview (safe, no root or disk writes)
# ------------------------------------------------------------------------------
if $DRYRUN; then
    echo "============================================================"
    echo " DRYRUN - SATA/SAS Hotplug Test Plan (v1.0.0)"
    echo "============================================================"
    echo "Case:             ${CASE_ID:-BATCH(R048_noio + R049_io)}"
    echo "Batch:            $BATCH"
    echo "Target SNs:       ${SNS:-<from --devices/--auto-ymtc>}"
    echo "Target Devices:   ${DEVICES:-<from --sns/--auto-ymtc>}"
    echo "Auto YMTC:        $AUTO_YMTC"
    echo "Loops per drive:  $LOOPS (total hotplugs = 2 x $LOOPS if 2 drives)"
    echo "Pull dwell:       ${WAIT_AFTER_PULL}s | Insert settle: ${WAIT_AFTER_INSERT}s"
    echo "Partition 1:      1MiB..${P1_END_MIB}MiB (EXT4, 1000MiB urandom + MD5)"
    echo "Partition 2:      ${P1_END_MIB}MiB..100% (XFS; IO mode=$P2_IO_MODE, size=$P2_FIO_SIZE)"
    echo "Verify MD5:       $([[ $MD5_END_ONLY == true ]] && echo 'Final post-test only' || echo 'Every loop (RO) + final')"
    echo "Expect Speed:     ${EXPECT_SPEED:-<match baseline>}"
    echo "ps3cli Ctrl:      $PS3_CTRL | Locate: $LOCATE_LED | LocateOnce: $LOCATE_ONCE"
    echo "Timeouts:         pull=${PULL_TIMEOUT}s insert=${INSERT_TIMEOUT}s (0=unlimited)"
    echo "Clear SEL:        $CLEAR_SEL"
    echo ""
    echo "Safety guards: refuses OS/mounted/LVM/RAID-VD disks (e.g. sda 3260-10i)."
    exit 0
fi

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Must run as root." >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# Tool verification
# ------------------------------------------------------------------------------
resolve_tool() {
    local t=$1 p
    p=$(command -v "$t" 2>/dev/null) || { echo "ERROR: Required tool '$t' not found." >&2; return 1; }
    echo "$p"
}

TOOL_SMARTCTL=$(resolve_tool smartctl) || exit 1
TOOL_PARTED=$(resolve_tool parted) || exit 1
TOOL_WIPEFS=$(resolve_tool wipefs) || exit 1
TOOL_MKFS_EXT4=$(resolve_tool mkfs.ext4) || exit 1
TOOL_MKFS_XFS=$(resolve_tool mkfs.xfs) || exit 1
TOOL_XFS_REPAIR=$(resolve_tool xfs_repair) || exit 1
TOOL_MD5SUM=$(resolve_tool md5sum) || exit 1
TOOL_LSBLK=$(resolve_tool lsblk) || exit 1
TOOL_LSSCSI=$(resolve_tool lsscsi) || exit 1
TOOL_IPMITOOL=$(resolve_tool ipmitool) || exit 1
TOOL_PYTHON=$(resolve_tool python3) || exit 1
TOOL_PARTPROBE=$(command -v partprobe 2>/dev/null || true)
TOOL_PS3CLI=$(command -v ps3cli 2>/dev/null || true)
for req in udevadm diff grep awk sed cut readlink tee mktemp date sync timeout mountpoint fdisk dd stat; do
    resolve_tool "$req" >/dev/null || exit 1
done
if [[ "$IO_MODE" == "with" || "$BATCH" == true ]]; then
    TOOL_FIO=$(resolve_tool fio) || exit 1
fi

# ------------------------------------------------------------------------------
# Shared helper functions
# ------------------------------------------------------------------------------
part_path() {
    local dev=$1 num=$2
    if [[ "${dev##*/}" =~ [0-9]$ ]]; then
        echo "${dev}p${num}"
    else
        echo "${dev}${num}"
    fi
}

is_safe_target_disk() {
    local dev=$1
    [[ -b "$dev" ]] || return 1
    local name=${dev##*/}
    local dtype model mounts holders
    dtype=$($TOOL_LSBLK -dn -o TYPE "$dev" 2>/dev/null | xargs)
    [[ "$dtype" == "disk" ]] || return 1
    model=$($TOOL_LSBLK -dn -o MODEL "$dev" 2>/dev/null | xargs)
    if [[ "$model" =~ 3260-10i|Virtual|RAID|Logical ]]; then
        return 1
    fi
    mounts=$($TOOL_LSBLK -nr -o MOUNTPOINTS "$dev" 2>/dev/null | tr -d '[:space:]')
    if [[ -n "$mounts" ]]; then
        return 1
    fi
    if $TOOL_LSBLK -nr -o TYPE "$dev" 2>/dev/null | grep -Eq '^(lvm|raid|crypt|dm)'; then
        return 1
    fi
    holders=$(ls -A "/sys/block/${name}/holders" 2>/dev/null || true)
    if [[ -n "$holders" ]]; then
        return 1
    fi
    return 0
}

get_disk_serial() {
    local dev=$1 sn
    sn=$($TOOL_LSBLK -dn -o SERIAL "$dev" 2>/dev/null | tr -d '[:space:]')
    if [[ -z "$sn" ]]; then
        sn=$($TOOL_SMARTCTL -i "$dev" 2>/dev/null | awk -F: '/Serial [Nn]umber:/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')
    fi
    echo "$sn"
}

find_dev_by_sn() {
    local target_sn=$1 node dev sn
    for node in /sys/block/sd*; do
        [[ -e "$node" ]] || continue
        dev="/dev/${node##*/}"
        [[ -b "$dev" ]] || continue
        sn=$(get_disk_serial "$dev")
        if [[ "$sn" == "$target_sn" ]]; then
            echo "$dev"
            return 0
        fi
    done
    return 1
}

# Resolve targets early (needed for both batch and single-case)
declare -a TARGET_SNS=()
declare -a INIT_DEVS=()

if [[ -n "$SNS" ]]; then
    IFS=',' read -ra _sn_arr <<< "$SNS"
    for s in "${_sn_arr[@]}"; do
        s=$(echo "$s" | xargs)
        [[ -n "$s" ]] || continue
        d=$(find_dev_by_sn "$s") || { echo "ERROR: Target SN '$s' not found in OS block devices." >&2; exit 1; }
        is_safe_target_disk "$d" || { echo "ERROR: Refusing unsafe/OS/mounted disk $d (SN=$s)" >&2; exit 1; }
        for ex in "${TARGET_SNS[@]}"; do [[ "$ex" != "$s" ]] || { echo "ERROR: Duplicate SN $s" >&2; exit 1; }; done
        TARGET_SNS+=("$s")
        INIT_DEVS+=("$d")
    done
elif [[ -n "$DEVICES" ]]; then
    IFS=',' read -ra _dev_arr <<< "$DEVICES"
    for d in "${_dev_arr[@]}"; do
        d=$(echo "$d" | xargs)
        [[ "$d" == /dev/* ]] || d="/dev/$d"
        is_safe_target_disk "$d" || { echo "ERROR: Refusing unsafe/missing/OS/mounted disk $d" >&2; exit 1; }
        s=$(get_disk_serial "$d")
        [[ -n "$s" ]] || { echo "ERROR: Cannot read serial number for $d" >&2; exit 1; }
        for ex in "${TARGET_SNS[@]}"; do [[ "$ex" != "$s" ]] || { echo "ERROR: Duplicate SN $s" >&2; exit 1; }; done
        TARGET_SNS+=("$s")
        INIT_DEVS+=("$d")
    done
elif $AUTO_YMTC; then
    for node in /sys/block/sd*; do
        [[ -e "$node" ]] || continue
        d="/dev/${node##*/}"
        is_safe_target_disk "$d" || continue
        m=$($TOOL_LSBLK -dn -o MODEL "$d" 2>/dev/null | xargs)
        [[ "$m" == *YMTC* ]] || continue
        s=$(get_disk_serial "$d")
        [[ -n "$s" ]] || continue
        TARGET_SNS+=("$s")
        INIT_DEVS+=("$d")
    done
fi

if (( ${#TARGET_SNS[@]} < 1 )); then
    echo "ERROR: No target SSDs resolved." >&2
    exit 1
elif (( ${#TARGET_SNS[@]} == 1 )); then
    echo "NOTE: Single-drive mode (${TARGET_SNS[0]}); standard spec lists >=2 drives."
fi

# ------------------------------------------------------------------------------
# Batch execution (noio -> io)
# ------------------------------------------------------------------------------
if $BATCH; then
    BATCH_ROOT="${OUTPUT_DIR:-${SCRIPT_DIR}/Test_Result_SATA_SAS_Batch_$(date +%Y%m%d_%H%M%S)}"
    mkdir -p "$BATCH_ROOT" || exit 1
    SN_LIST=$(IFS=,; echo "${TARGET_SNS[*]}")
    COMMON_ARGS=(
        --sns "$SN_LIST"
        --loops "$LOOPS"
        --wait-pull "$WAIT_AFTER_PULL"
        --wait-insert "$WAIT_AFTER_INSERT"
        --pull-timeout "$PULL_TIMEOUT"
        --insert-timeout "$INSERT_TIMEOUT"
        --p1-size-mib "$(( P1_END_MIB - 1 ))"
        --p2-io-mode "$P2_IO_MODE"
        --p2-fio-size "$P2_FIO_SIZE"
        --ps3-ctrl "$PS3_CTRL"
    )
    [[ -n "$EXPECT_SPEED" ]] && COMMON_ARGS+=(--expect-speed "$EXPECT_SPEED")
    $LOCATE_LED && COMMON_ARGS+=(--locate)
    $NEIGHBOR_IO && COMMON_ARGS+=(--neighbor-io)
    $MD5_END_ONLY && COMMON_ARGS+=(--md5-end-only)
    $SKIP_SETUP && COMMON_ARGS+=(--skip-setup)
    $CLEAR_SEL || COMMON_ARGS+=(--no-clear-sel)
    $ALLOW_HDD_UNC && COMMON_ARGS+=(--allow-hdd-unc)

    NOIO_ARGS=("${COMMON_ARGS[@]}")
    $LOCATE_ONCE && NOIO_ARGS+=(--locate-once)

    echo "=== BATCH START: noio -> io | Targets: $SN_LIST ==="
    bash "$0" --case noio "${NOIO_ARGS[@]}" --output "${BATCH_ROOT}/SATA_SAS_R048_不带IO慢插"
    rc1=$?
    if (( rc1 != 0 )); then
        echo "BATCH STOPPED: R048_noio failed (rc=$rc1)." >&2
        exit "$rc1"
    fi
    IO_ARGS=("${COMMON_ARGS[@]}" --skip-setup)
    bash "$0" --case io "${IO_ARGS[@]}" --output "${BATCH_ROOT}/SATA_SAS_R049_带IO慢插"
    rc2=$?
    echo "=== BATCH FINISHED: noio_rc=$rc1 io_rc=$rc2 | Root=$BATCH_ROOT ==="
    exit "$rc2"
fi

# ------------------------------------------------------------------------------
# Output directory & Logging
# ------------------------------------------------------------------------------
DATE_TAG=$(date +%Y%m%d_%H%M%S)
if [[ -z "$OUTPUT_DIR" ]]; then
    OUTPUT_DIR="${SCRIPT_DIR}/Test_Result_SATA_SAS_${CASE_ID}_${DATE_TAG}"
fi
mkdir -p "$OUTPUT_DIR" || { echo "ERROR: Cannot create $OUTPUT_DIR" >&2; exit 1; }

RUN_LOG="${OUTPUT_DIR}/run_log.txt"
SUMMARY_LOG="${OUTPUT_DIR}/result_summary.log"
CSV_FILE="${OUTPUT_DIR}/final_results.csv"
MNT_ROOT=$(mktemp -d /mnt/sata_sas_hotplug.XXXXXX) || exit 1

printf '\xEF\xBB\xBF' > "$CSV_FILE"
echo "Loop,Device,HCTL,Slot,SN,Model,Case,Result,NegSpeed,BaselineSpeed,MD5,SMART,P2_IO,Details" >> "$CSV_FILE"

log_run() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

log_summary() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "$msg" >> "$SUMMARY_LOG"
    echo "$msg"
}

exec > >(tee -a "$RUN_LOG") 2>&1
printf "Command:"
printf " %q" "${RUN_COMMAND[@]}"
printf "\nStarted=%s\n" "$(date -Is)"

TARGET_FIO_PID=""
BG_FIO_PIDS=""
ACTIVE_P2_MNT=""
ACTIVE_LOCATE_SPEC=""
SUMMARY_WRITTEN=false

stop_owned_fio() {
    local pid=$1 out=${2:-/dev/null} cnt rc
    [[ -n "$pid" ]] || return 0
    kill -INT "$pid" 2>/dev/null || :
    for ((cnt=0; cnt<20; cnt++)); do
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
    wait "$pid" 2>/dev/null
    rc=$?
    printf 'pid=%s|exit=%s\n' "$pid" "$rc" >> "$out"
}

kill_all_fio() {
    local pid
    if [[ -n "$TARGET_FIO_PID" ]]; then
        stop_owned_fio "$TARGET_FIO_PID" "$OUTPUT_DIR/fio_cleanup.log"
        TARGET_FIO_PID=""
    fi
    for pid in $BG_FIO_PIDS; do
        stop_owned_fio "$pid" "$OUTPUT_DIR/fio_cleanup.log"
    done
    BG_FIO_PIDS=""
}

safe_umount() {
    local mnt=$1
    [[ -n "$mnt" ]] || return 0
    if mountpoint -q "$mnt" 2>/dev/null; then
        timeout 10 umount "$mnt" 2>/dev/null || timeout 10 umount -l "$mnt" 2>/dev/null || :
    fi
}

cleanup_exit() {
    local rc=$?
    kill_all_fio
    if [[ -n "$ACTIVE_LOCATE_SPEC" && -n "$TOOL_PS3CLI" ]]; then
        read -ra _ps3_cleanup <<< "$ACTIVE_LOCATE_SPEC"
        $TOOL_PS3CLI "${_ps3_cleanup[@]}" abort locate nolog >/dev/null 2>&1 || :
        ACTIVE_LOCATE_SPEC=""
    fi
    safe_umount "$ACTIVE_P2_MNT"
    for d in "$MNT_ROOT"/*; do
        [[ -d "$d" ]] && safe_umount "$d"
    done
    rm -rf "$MNT_ROOT" 2>/dev/null || :
    dmesg > "$OUTPUT_DIR/exit_dmesg.log" 2>&1 || :
    $TOOL_IPMITOOL sel elist > "$OUTPUT_DIR/exit_bmc_sel.log" 2>&1 || :
    printf 'Finished=%s ExitCode=%s\n' "$(date -Is)" "$rc" | tee "$OUTPUT_DIR/exit_status.txt"
    trap - EXIT
    exit "$rc"
}
trap cleanup_exit EXIT
trap 'log_run "Interrupted by signal."; exit 130' INT TERM

# ------------------------------------------------------------------------------
# Controller & Link / SMART Helpers
# ------------------------------------------------------------------------------
detect_ps3_ctrl() {
    [[ -n "$TOOL_PS3CLI" && "$PS3_CTRL" != "none" ]] || { echo ""; return; }
    if [[ "$PS3_CTRL" != "auto" ]]; then
        echo "$PS3_CTRL"
        return
    fi
    local c out sn0="${TARGET_SNS[0]}"
    for c in 1 0 2 3; do
        out=$($TOOL_PS3CLI "/c${c}" "/eall" "/sall" show all nolog 2>/dev/null || true)
        if grep -qF "$sn0" <<< "$out"; then
            echo "$c"
            return
        fi
    done
    echo ""
}

RESOLVED_PS3_CTRL=$(detect_ps3_ctrl)

query_ps3_map_json() {
    local ctrl=$1 out_file=$2
    [[ -n "$ctrl" && -n "$TOOL_PS3CLI" ]] || return 1
    $TOOL_PS3CLI "/c${ctrl}" "/eall" "/sall" show all nolog > "$out_file" 2>&1 || return 1
    $TOOL_PYTHON - "$out_file" <<'PY_PS3'
import json, re, sys
txt = open(sys.argv[1], encoding="utf-8", errors="replace").read()
blocks = re.split(r'(?=^\s*Drive /c\d+/e\d+/s\d+:)', txt, flags=re.M)
res = {}
for b in blocks:
    m_hdr = re.search(r'Drive (/c\d+)/e(\d+)/s(\d+):', b)
    if not m_hdr:
        continue
    cpath, eid, slt = m_hdr.group(1), m_hdr.group(2), m_hdr.group(3)
    path = f"{cpath} /e{eid} /s{slt}"
    m_row = re.search(r'\|\s*' + re.escape(f"{eid}:{slt}") + r'\s*\|\s*(\d+)\s*\|\s*(\S+)\s*\|', b)
    m_sn = re.search(r'^\s*SN\s*=\s*(\S+)', b, re.M)
    m_dspd = re.search(r'^\s*Device Speed\s*=\s*(.+)$', b, re.M)
    m_lspd = re.search(r'^\s*Link Speed\s*=\s*(.+)$', b, re.M)
    m_med = re.search(r'^\s*Media Error Count\s*=\s*(\d+)', b, re.M)
    m_oth = re.search(r'^\s*Other Error Count\s*=\s*(\d+)', b, re.M)
    m_pfa = re.search(r'^\s*Predictive Failure Analysis\s*=\s*(\S+)', b, re.M)
    if m_sn:
        res[m_sn.group(1).strip()] = {
            "path": path,
            "eid_slt": f"{eid}:{slt}",
            "did": m_row.group(1) if m_row else "",
            "state": m_row.group(2) if m_row else "",
            "device_speed": m_dspd.group(1).strip() if m_dspd else "",
            "link_speed": m_lspd.group(1).strip() if m_lspd else "",
            "media_err": int(m_med.group(1)) if m_med else 0,
            "other_err": int(m_oth.group(1)) if m_oth else 0,
            "pfa": m_pfa.group(1).strip() if m_pfa else "",
        }
print(json.dumps(res, ensure_ascii=False))
PY_PS3
}

get_ps3_field() {
    local ps3_json=$1 sn=$2 field=$3
    $TOOL_PYTHON - "$ps3_json" "$sn" "$field" <<'PY_GET'
import json, sys
data = json.loads(sys.argv[1]) if sys.argv[1] else {}
print(data.get(sys.argv[2], {}).get(sys.argv[3], ""))
PY_GET
}

capture_smart_and_parse() {
    local dev=$1 out_prefix=$2 ps3_ctrl=$3 sn=$4
    local smart_a="${out_prefix}_smartctl_a.txt"
    local smart_x="${out_prefix}_smartctl_x.txt"
    local ps3_raw="${out_prefix}_ps3cli.txt"
    local rc_a=0 rc_x=0
    $TOOL_SMARTCTL -a "$dev" > "$smart_a" 2>&1 || rc_a=$?
    $TOOL_SMARTCTL -x "$dev" > "$smart_x" 2>&1 || rc_x=$?
    if (( (rc_a & 7) != 0 )); then
        echo '{"ok":false,"reason":"smartctl_failed"}'
        return 1
    fi
    local ps3_json="{}"
    if [[ -n "$ps3_ctrl" ]]; then
        ps3_json=$(query_ps3_map_json "$ps3_ctrl" "$ps3_raw" || echo "{}")
    fi
    $TOOL_PYTHON - "$smart_a" "$ps3_json" "$sn" <<'PY_PARSE'
import json, re, sys
txt = open(sys.argv[1], encoding="utf-8", errors="replace").read()
ps3_all = json.loads(sys.argv[2]) if sys.argv[2] else {}
sn = sys.argv[3]
ps3 = ps3_all.get(sn, {})

health = "UNKNOWN"
m_h = re.search(r'SMART overall-health self-assessment test result:\s*(\S+)', txt)
if m_h:
    health = m_h.group(1).strip()
else:
    m_sas = re.search(r'SMART Health Status:\s*(\S+)', txt)
    if m_sas:
        health = m_sas.group(1).strip()

neg_speed = ""
m_sata = re.search(r'SATA Version is:.*?\(current:\s*([^)]+)\)', txt)
if m_sata:
    neg_speed = m_sata.group(1).strip()
elif ps3.get("link_speed"):
    neg_speed = ps3["link_speed"]
else:
    m_sas_spd = re.search(r'(?:Transport protocol|Current).*?(\d+(?:\.\d+)?\s*Gb/s)', txt, re.I)
    if m_sas_spd:
        neg_speed = m_sas_spd.group(1).strip()

err_log_clean = True
if re.search(r'Error Log Version', txt) and not re.search(r'No Errors Logged', txt):
    err_log_clean = False
m_ata_cnt = re.search(r'ATA Error Count:\s*(\d+)', txt)
ata_err_cnt = int(m_ata_cnt.group(1)) if m_ata_cnt else 0
if ata_err_cnt > 0:
    err_log_clean = False

attrs = {}
for line in txt.splitlines():
    m = re.match(r'^\s*(\d+)\s+(\S+)\s+0x[0-9a-fA-F]+\s+\d+\s+\d+\s+\d+\s+\S+\s+\S+\s+\S+\s+(\d+)', line)
    if m:
        attrs[m.group(1)] = {"name": m.group(2), "raw": int(m.group(3))}

out = {
    "ok": True,
    "health": health,
    "neg_speed": neg_speed,
    "ps3_link_speed": ps3.get("link_speed", ""),
    "ps3_device_speed": ps3.get("device_speed", ""),
    "ps3_state": ps3.get("state", ""),
    "ps3_slot": ps3.get("eid_slt", ""),
    "ps3_path": ps3.get("path", ""),
    "ps3_media_err": ps3.get("media_err", 0),
    "ps3_other_err": ps3.get("other_err", 0),
    "ps3_pfa": ps3.get("pfa", ""),
    "err_log_clean": err_log_clean,
    "ata_err_cnt": ata_err_cnt,
    "attrs": attrs,
}
print(json.dumps(out, ensure_ascii=False))
PY_PARSE
}

check_smart_and_speed_delta() {
    local base_json=$1 cur_json=$2 expect_speed=$3 allow_unc=$4
    $TOOL_PYTHON - "$base_json" "$cur_json" "$expect_speed" "$allow_unc" <<'PY_CMP'
import json, sys
b = json.loads(sys.argv[1])
c = json.loads(sys.argv[2])
exp_spd = sys.argv[3].strip()
allow_unc = sys.argv[4] == "true"

if not c.get("ok"):
    print("FAIL|N/A|FAIL|SMART_Read_Failed")
    sys.exit(0)

issues = []
health = c.get("health", "")
if health not in ("PASSED", "OK"):
    issues.append(f"Health={health}")

if not c.get("err_log_clean", False):
    issues.append(f"SMART_ErrorLog(cnt={c.get('ata_err_cnt')})")

# Critical SSD counters: must not increase relative to baseline
watch_ids = ["5", "181", "182", "183", "184", "187", "188", "197", "198", "199"]
b_attrs = b.get("attrs", {})
c_attrs = c.get("attrs", {})
for aid in watch_ids:
    if allow_unc and aid in ("187", "197", "198"):
        continue
    bv = b_attrs.get(aid, {}).get("raw", 0)
    cv = c_attrs.get(aid, {}).get("raw", 0)
    aname = c_attrs.get(aid, {}).get("name", f"ID{aid}")
    if cv > bv:
        issues.append(f"{aname}({bv}->{cv})")

if not allow_unc:
    if c.get("ps3_media_err", 0) > b.get("ps3_media_err", 0):
        issues.append(f"PS3_MediaErr({b.get('ps3_media_err')}->{c.get('ps3_media_err')})")
if c.get("ps3_other_err", 0) > b.get("ps3_other_err", 0):
    issues.append(f"PS3_OtherErr({b.get('ps3_other_err')}->{c.get('ps3_other_err')})")
if c.get("ps3_pfa", "") not in ("", "No"):
    issues.append(f"PS3_PFA={c.get('ps3_pfa')}")

cur_spd = c.get("neg_speed", "") or "N/A"
base_spd = b.get("neg_speed", "") or "N/A"
target_spd = exp_spd if exp_spd else base_spd
spd_ok = True
if target_spd != "N/A":
    if cur_spd.replace(" ", "").lower() != target_spd.replace(" ", "").lower():
        spd_ok = False
        issues.append(f"Speed({cur_spd}!=exp:{target_spd})")
if c.get("ps3_link_speed") and exp_spd:
    if c["ps3_link_speed"].replace(" ", "").lower() != exp_spd.replace(" ", "").lower():
        spd_ok = False
        issues.append(f"PS3LinkSpeed({c['ps3_link_speed']}!=exp:{exp_spd})")
if b.get("ps3_state") and c.get("ps3_state") != b.get("ps3_state"):
    issues.append(f"PS3State({b.get('ps3_state')}->{c.get('ps3_state')})")

smart_ok = len([x for x in issues if not x.startswith("Speed(") and not x.startswith("PS3LinkSpeed(") and not x.startswith("PS3State=")]) == 0
status = "PASS" if not issues else "FAIL"
print(f"{status}|{cur_spd}|{'PASS' if smart_ok else 'FAIL'}|{';'.join(issues) if issues else 'None'}")
PY_CMP
}

wait_io_progress() {
    local pid=$1 dev=$2 out=$3
    local bname=${dev##*/}
    local before now io_before io_now attempt
    [[ -r "/sys/class/block/${bname}/stat" ]] || return 1
    before=$(awk '{printf "%.0f\n", $3+$7}' "/sys/class/block/${bname}/stat")
    io_before=$(awk '/^(read_bytes|write_bytes):/ {t+=$2} END{printf "%.0f\n", t}' "/proc/${pid}/io" 2>/dev/null || echo 0)
    for ((attempt=0; attempt<120; attempt++)); do
        kill -0 "$pid" 2>/dev/null || { log_run "ERROR: fio exited before IO became active on $dev"; return 1; }
        sleep 1
        kill -0 "$pid" 2>/dev/null || { log_run "ERROR: fio exited before IO became active on $dev"; return 1; }
        now=$(awk '{printf "%.0f\n", $3+$7}' "/sys/class/block/${bname}/stat" 2>/dev/null || echo 0)
        io_now=$(awk '/^(read_bytes|write_bytes):/ {t+=$2} END{printf "%.0f\n", t}' "/proc/${pid}/io" 2>/dev/null || echo 0)
        if (( now > before && io_now > io_before )); then
            printf '%s|%s|pid=%s|sectors=%s->%s|bytes=%s->%s\n' "$(date -Is)" "$dev" "$pid" "$before" "$now" "$io_before" "$io_now" >> "$out"
            return 0
        fi
    done
    log_run "ERROR: IO did not become active within 120s on $dev"
    return 1
}

check_fio_json() {
    local json_file=$1 allow_interrupted=$2
    $TOOL_PYTHON - "$json_file" "$allow_interrupted" <<'PY_FIO'
import json, re, sys
allow_int = sys.argv[2] == "true"
try:
    raw = open(sys.argv[1], encoding="utf-8", errors="replace").read()
    raw = re.sub(r"\A\s*(?:fio: terminating on signal \d+[ \t]*\r?\n\s*)+", "", raw)
    data = json.loads(raw)
    jobs = data.get("jobs", [])
    if not jobs:
        print("FAIL|no_jobs")
        sys.exit(1)
    total_r = sum(j.get("read", {}).get("total_ios", 0) for j in jobs)
    total_w = sum(j.get("write", {}).get("total_ios", 0) for j in jobs)
    errs = [j.get("error", -1) for j in jobs]
    if allow_int:
        ok = (total_r + total_w) > 0
    else:
        ok = all(e == 0 for e in errs) and (total_r + total_w) > 0
    print(f"{'PASS' if ok else 'FAIL'}|read_ios={total_r},write_ios={total_w},errors={errs}")
    sys.exit(0 if ok else 1)
except Exception as exc:
    print(f"FAIL|{exc}")
    sys.exit(1)
PY_FIO
}

# ------------------------------------------------------------------------------
# Step 0 & 2: Environment & Baseline Collection
# ------------------------------------------------------------------------------
log_run "=== SATA_SAS Hotplug Test Started: $CASE_ID ==="
log_run "Host: $(hostname) | Kernel: $(uname -r) | ps3_ctrl=${RESOLVED_PS3_CTRL:-none}"
log_run "Targets (${#TARGET_SNS[@]}): ${TARGET_SNS[*]}"

BASE_DIR="${OUTPUT_DIR}/00_baseline"
mkdir -p "$BASE_DIR"

{
    uname -a
    cat /proc/cmdline
    echo "--- LSBLK ---"
    $TOOL_LSBLK -o NAME,HCTL,SIZE,MODEL,SERIAL,TRAN,ROTA,TYPE,MOUNTPOINTS
    echo "--- LSSCSI ---"
    $TOOL_LSSCSI -g
    echo "--- LSPCI ---"
    lspci -nn | grep -iE 'raid|sas|sata|storage|1ff2' || true
    echo "--- IPMI MC ---"
    $TOOL_IPMITOOL mc info 2>&1 || true
    echo "--- TOOL VERSIONS ---"
    $TOOL_SMARTCTL --version | head -n 2
    $TOOL_PARTED --version | head -n 1
    $TOOL_MKFS_XFS -V 2>&1 || true
    [[ -n "$TOOL_FIO" ]] && $TOOL_FIO --version
    [[ -n "$TOOL_PS3CLI" && -n "$RESOLVED_PS3_CTRL" ]] && $TOOL_PS3CLI "/c${RESOLVED_PS3_CTRL}" show nolog 2>&1 || true
} > "${BASE_DIR}/00_environment.txt" 2>&1

dmesg > "${BASE_DIR}/00_initial_dmesg.log" 2>&1
dmesg -c > "${BASE_DIR}/00_initial_dmesg_cleared.log" 2>&1 || true
$TOOL_IPMITOOL sel elist > "${BASE_DIR}/00_initial_bmc_sel.log" 2>&1 || true
if $CLEAR_SEL; then
    $TOOL_IPMITOOL sel clear > "${BASE_DIR}/00_initial_sel_clear.log" 2>&1 || true
fi
fdisk -l > "${BASE_DIR}/00_initial_fdisk_all.log" 2>&1 || true

# All present block devices baseline (protecting OS sda etc.)
declare -a BASELINE_ALL_SNS=()
for node in /sys/block/sd*; do
    [[ -e "$node" ]] || continue
    d="/dev/${node##*/}"
    s=$(get_disk_serial "$d")
    m=$($TOOL_LSBLK -dn -o MODEL "$d" 2>/dev/null | xargs)
    printf '%s|%s|%s\n' "$d" "$s" "$m" >> "${BASE_DIR}/00_all_sd_baseline.txt"
    [[ -n "$s" ]] && BASELINE_ALL_SNS+=("$s")
done

declare -a TEST_DEVS=()
declare -a TEST_MODELS=()
declare -a TEST_SLOTS=()
declare -a TEST_PS3_PATHS=()
declare -a TEST_BASE_JSON=()
declare -a TEST_BASE_SPEED=()
declare -a TEST_MD5_PRE=()

for ((i=0; i<${#TARGET_SNS[@]}; i++)); do
    sn="${TARGET_SNS[$i]}"
    dev="${INIT_DEVS[$i]}"
    model=$($TOOL_LSBLK -dn -o MODEL "$dev" 2>/dev/null | xargs | tr ' ' '_')
    TEST_DEVS[$i]="$dev"
    TEST_MODELS[$i]="$model"

    base_json=$(capture_smart_and_parse "$dev" "${BASE_DIR}/00_target_${i}_${sn}" "$RESOLVED_PS3_CTRL" "$sn") || {
        echo "ERROR: Baseline SMART read failed on $dev ($sn)" >&2
        exit 1
    }
    TEST_BASE_JSON[$i]="$base_json"
    base_spd=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('neg_speed','N/A'))" "$base_json")
    slot=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('ps3_slot','') or 'N/A')" "$base_json")
    ps3p=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('ps3_path',''))" "$base_json")
    health=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('health','UNKNOWN'))" "$base_json")

    TEST_BASE_SPEED[$i]="$base_spd"
    TEST_SLOTS[$i]="$slot"
    TEST_PS3_PATHS[$i]="$ps3p"
    log_run "  Target[$i]: dev=$dev sn=$sn model=$model slot=$slot speed=$base_spd health=$health"
done

# ------------------------------------------------------------------------------
# Step 3 & 4: One-Time Partitioning (p1 EXT4 >=10GB, p2 XFS), 1GB File & MD5
# ------------------------------------------------------------------------------
SETUP_DIR="${OUTPUT_DIR}/01_partition_setup"
mkdir -p "$SETUP_DIR"

find_p1_test_pair() {
    local mnt=$1
    if [[ -f "${mnt}/test_1g.bin" && -f "${mnt}/test_1g.bin.md5" ]]; then
        echo "test_1g.bin|test_1g.bin.md5"
        return 0
    elif [[ -f "${mnt}/test_1gb.bin" && -f "${mnt}/test_1gb.md5" ]]; then
        echo "test_1gb.bin|test_1gb.md5"
        return 0
    fi
    return 1
}

prepare_drive() {
    local idx=$1
    local dev="${TEST_DEVS[$idx]}"
    local sn="${TARGET_SNS[$idx]}"
    local mnt_p1="${MNT_ROOT}/p1_${idx}"
    local mnt_p2="${MNT_ROOT}/p2_${idx}"
    mkdir -p "$mnt_p1" "$mnt_p2"

    is_safe_target_disk "$dev" || { log_run "ERROR: Unsafe disk $dev"; return 1; }
    local p1 p2
    p1=$(part_path "$dev" 1)
    p2=$(part_path "$dev" 2)

    if ! $SKIP_SETUP; then
        log_run "[Setup] Partitioning $dev ($sn): p1=EXT4(1MiB..${P1_END_MIB}MiB), p2=XFS(rest)..."
        umount "${dev}"* 2>/dev/null || true
        $TOOL_WIPEFS -a "$dev" > "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1
        $TOOL_PARTED -s "$dev" mklabel gpt >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1
        $TOOL_PARTED -s "$dev" mkpart primary ext4 1MiB "${P1_END_MIB}MiB" >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1
        $TOOL_PARTED -s "$dev" mkpart primary xfs "${P1_END_MIB}MiB" 100% >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1
        [[ -n "$TOOL_PARTPROBE" ]] && $TOOL_PARTPROBE "$dev" >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || true
        udevadm settle --timeout=30 || return 1

        local w=0
        until [[ -b "$p1" && -b "$p2" ]]; do
            sleep 1; ((w++))
            (( w < 30 )) || { log_run "ERROR: Partition nodes $p1/$p2 did not appear"; return 1; }
        done

        $TOOL_MKFS_EXT4 -F -q "$p1" >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1
        $TOOL_MKFS_XFS -f -q "$p2" >> "${SETUP_DIR}/partition_${sn}.log" 2>&1 || return 1

        log_run "[Setup] Writing 1000MiB urandom test file on $p1 and recording MD5..."
        mount "$p1" "$mnt_p1" || return 1
        dd if=/dev/urandom of="${mnt_p1}/test_1g.bin" bs=1M count=1000 conv=fsync status=none || return 1
        (cd "$mnt_p1" && $TOOL_MD5SUM test_1g.bin > test_1g.bin.md5) || return 1
        local md5_val
        md5_val=$(awk '{print $1}' "${mnt_p1}/test_1g.bin.md5")
        [[ "$md5_val" =~ ^[0-9a-f]{32}$ ]] || return 1
        echo "$md5_val" > "${SETUP_DIR}/md5_pre_${sn}.txt"
        cp -f "${mnt_p1}/test_1g.bin.md5" "${SETUP_DIR}/test_1g.bin.md5_${sn}"
        TEST_MD5_PRE[$idx]="$md5_val"
        sync
        umount "$mnt_p1" || return 1
        log_run "  $sn p1 MD5 = $md5_val"

        if [[ "$IO_MODE" == "with" && "$P2_IO_MODE" == "xfs" ]]; then
            log_run "[Setup] Seeding XFS working file ($P2_FIO_SIZE) on $p2 for seq 50/50 rw..."
            mount "$p2" "$mnt_p2" || return 1
            $TOOL_FIO --name="seed_${sn}" --filename="${mnt_p2}/p2_rw_test.dat" --size="$P2_FIO_SIZE" \
                --ioengine=libaio --direct=1 --rw=write --bs=1M --iodepth=16 --numjobs=1 \
                --output="${SETUP_DIR}/seed_p2_${sn}.log" >/dev/null 2>&1 || return 1
            sync
            umount "$mnt_p2" || return 1
        fi
    else
        [[ -b "$p1" && -b "$p2" ]] || { log_run "ERROR: Existing partitions $p1/$p2 missing for --skip-setup"; return 1; }
        mount -o ro "$p1" "$mnt_p1" || return 1
        local pair bin_f md5_f md5_val actual_md5
        pair=$(find_p1_test_pair "$mnt_p1") || { umount "$mnt_p1"; log_run "ERROR: Existing test_1g.bin/test_1gb.bin missing on $p1"; return 1; }
        bin_f="${pair%%|*}"
        md5_f="${pair##*|}"
        md5_val=$(awk '{print $1}' "${mnt_p1}/${md5_f}")
        actual_md5=$($TOOL_MD5SUM "${mnt_p1}/${bin_f}" | awk '{print $1}')
        umount "$mnt_p1" || return 1
        [[ "$md5_val" =~ ^[0-9a-f]{32}$ && "$md5_val" == "$actual_md5" ]] || {
            log_run "ERROR: Existing MD5 mismatch on $p1 ($md5_val vs $actual_md5)"
            return 1
        }
        echo "$md5_val" > "${SETUP_DIR}/md5_pre_${sn}.txt"
        TEST_MD5_PRE[$idx]="$md5_val"
        log_run "[Setup] Verified & reused existing $p1 ($bin_f) MD5 = $md5_val"

        if [[ "$IO_MODE" == "with" && "$P2_IO_MODE" == "xfs" ]]; then
            mount_p2_xfs_ready "$p2" "$mnt_p2" "$SETUP_DIR" "$sn" || return 1
            if [[ ! -f "${mnt_p2}/p2_rw_test.dat" ]]; then
                log_run "[Setup] Seeding XFS working file ($P2_FIO_SIZE) on existing $p2..."
                $TOOL_FIO --name="seed_${sn}" --filename="${mnt_p2}/p2_rw_test.dat" --size="$P2_FIO_SIZE" \
                    --ioengine=libaio --direct=1 --rw=write --bs=1M --iodepth=16 --numjobs=1 \
                    --output="${SETUP_DIR}/seed_p2_${sn}.log" >/dev/null 2>&1 || { umount "$mnt_p2" 2>/dev/null || :; return 1; }
                sync
            fi
            umount "$mnt_p2" || return 1
        fi
    fi

    $TOOL_LSBLK -o NAME,FSTYPE,SIZE,MOUNTPOINTS "$dev" > "${SETUP_DIR}/layout_${sn}.txt" 2>&1 || true
    return 0
}

# ------------------------------------------------------------------------------
# Verification & Filesystem Helpers
# ------------------------------------------------------------------------------
verify_p1_md5() {
    local dev=$1 expected_md5=$2 out_file=$3 mnt_dir=$4
    local p1
    p1=$(part_path "$dev" 1)
    [[ -b "$p1" ]] || { echo "FAIL|missing_p1" > "$out_file"; return 1; }
    mkdir -p "$mnt_dir"
    if ! mount -o ro "$p1" "$mnt_dir" 2>> "$out_file"; then
        echo "FAIL|mount_p1_failed" >> "$out_file"
        return 1
    fi
    local rc=0 actual="" stored="" pair bin_f md5_f
    if pair=$(find_p1_test_pair "$mnt_dir"); then
        bin_f="${pair%%|*}"
        md5_f="${pair##*|}"
        actual=$($TOOL_MD5SUM "${mnt_dir}/${bin_f}" | awk '{print $1}')
        stored=$(awk '{print $1}' "${mnt_dir}/${md5_f}")
        printf 'file=%s\nexpected=%s\nstored_in_p1=%s\nactual=%s\n' "$bin_f" "$expected_md5" "$stored" "$actual" > "$out_file"
        if [[ "$actual" != "$expected_md5" || "$stored" != "$expected_md5" ]]; then
            rc=1
        fi
    else
        echo "FAIL|file_missing_in_p1" > "$out_file"
        rc=1
    fi
    umount "$mnt_dir" || rc=1
    return $rc
}

mount_p2_xfs_ready() {
    local p2=$1 mnt_p2=$2 loop_dir=$3 sn=$4
    mkdir -p "$mnt_p2"
    if mount "$p2" "$mnt_p2" 2>> "${loop_dir}/p2_mount.log"; then
        return 0
    fi
    log_run "  WARNING: $p2 XFS mount failed, running xfs_repair..."
    $TOOL_XFS_REPAIR "$p2" >> "${loop_dir}/p2_xfs_repair.log" 2>&1 || true
    if mount "$p2" "$mnt_p2" 2>> "${loop_dir}/p2_mount.log"; then
        return 0
    fi
    log_run "  WARNING: $p2 XFS dirty log, running xfs_repair -L..."
    $TOOL_XFS_REPAIR -L "$p2" >> "${loop_dir}/p2_xfs_repair.log" 2>&1 || true
    if mount "$p2" "$mnt_p2" 2>> "${loop_dir}/p2_mount.log"; then
        return 0
    fi
    log_run "  WARNING: $p2 XFS repair mount failed; reformatting p2 only (p1 untouched)..."
    $TOOL_MKFS_XFS -f -q "$p2" >> "${loop_dir}/p2_mount.log" 2>&1 || return 1
    mount "$p2" "$mnt_p2" 2>> "${loop_dir}/p2_mount.log" || return 1
    $TOOL_FIO --name="reseed_${sn}" --filename="${mnt_p2}/p2_rw_test.dat" --size="$P2_FIO_SIZE" \
        --ioengine=libaio --direct=1 --rw=write --bs=1M --iodepth=16 --numjobs=1 \
        --output="${loop_dir}/p2_reseed.log" >/dev/null 2>&1 || return 1
    return 0
}

verify_p2_fs_rw() {
    local dev=$1 out_file=$2 mnt_p2=$3
    local p2
    p2=$(part_path "$dev" 2)
    [[ -b "$p2" ]] || { echo "FAIL|missing_p2" > "$out_file"; return 1; }
    mkdir -p "$mnt_p2"
    if ! mount "$p2" "$mnt_p2" 2> "$out_file"; then
        $TOOL_XFS_REPAIR "$p2" >> "$out_file" 2>&1 || true
        if ! mount "$p2" "$mnt_p2" 2>> "$out_file"; then
            $TOOL_XFS_REPAIR -L "$p2" >> "$out_file" 2>&1 || true
            if ! mount "$p2" "$mnt_p2" 2>> "$out_file"; then
                $TOOL_MKFS_XFS -f -q "$p2" >> "$out_file" 2>&1 || return 1
                mount "$p2" "$mnt_p2" 2>> "$out_file" || return 1
            fi
        fi
    fi
    local rc=0
    if dd if=/dev/urandom of="${mnt_p2}/.rw_verify.tmp" bs=1M count=16 conv=fsync status=none 2>> "$out_file"; then
        local m1 m2
        m1=$($TOOL_MD5SUM "${mnt_p2}/.rw_verify.tmp" | awk '{print $1}')
        sync
        m2=$($TOOL_MD5SUM "${mnt_p2}/.rw_verify.tmp" | awk '{print $1}')
        rm -f "${mnt_p2}/.rw_verify.tmp"
        [[ -n "$m1" && "$m1" == "$m2" ]] || rc=1
        echo "p2_rw_verify=${m1}:${m2}" >> "$out_file"
    else
        rc=1
    fi
    umount "$mnt_p2" || rc=1
    return $rc
}

for ((i=0; i<${#TARGET_SNS[@]}; i++)); do
    prepare_drive "$i" || { log_run "FATAL: Setup failed for ${TARGET_SNS[$i]}"; exit 1; }
done

# ------------------------------------------------------------------------------
# Hotplug Cycle Loop
# ------------------------------------------------------------------------------
declare -A RESULT_OVERALL
TOTAL_PASS=0
TOTAL_FAIL=0

run_single_cycle() {
    local idx=$1
    local loop=$2
    local sn="${TARGET_SNS[$idx]}"
    local model="${TEST_MODELS[$idx]}"
    local dev
    dev=$(find_dev_by_sn "$sn") || { log_run "ERROR: Target SN=$sn missing before Loop $loop"; return 1; }
    TEST_DEVS[$idx]="$dev"
    local dev_name=${dev##*/}
    local hctl=$($TOOL_LSBLK -dn -o HCTL "$dev" 2>/dev/null | xargs)
    local p2=$(part_path "$dev" 2)

    local loop_dir="${OUTPUT_DIR}/Drive_${idx}_${sn}/Loop_$(printf '%02d' "$loop")"
    mkdir -p "$loop_dir"

    log_run "----------------------------------------------------------------"
    log_run "Cycle $loop/$LOOPS | Target[$idx] $dev ($sn) | Case=$CASE_ID"
    log_run "----------------------------------------------------------------"

    # Pre-pull snapshot
    local pre_json
    pre_json=$(capture_smart_and_parse "$dev" "${loop_dir}/01_pre" "$RESOLVED_PS3_CTRL" "$sn") || return 1
    local pre_slot ps3_path
    pre_slot=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('ps3_slot','') or 'N/A')" "$pre_json")
    ps3_path=$($TOOL_PYTHON -c "import json,sys; print(json.loads(sys.argv[1]).get('ps3_path',''))" "$pre_json")
    dmesg -c > "${loop_dir}/01_dmesg_pre_cleared.log" 2>&1 || true

    # Start IO if IO_MODE=with
    local p2_io_status="N/A"
    local mnt_p2="${MNT_ROOT}/p2_run_${idx}"
    local -a bg_fio_logs=()
    if [[ "$IO_MODE" == "with" ]]; then
        if $NEIGHBOR_IO; then
            for ((j=0; j<${#TARGET_SNS[@]}; j++)); do
                [[ $j -eq $idx ]] && continue
                local ndev
                ndev=$(find_dev_by_sn "${TARGET_SNS[$j]}") || continue
                local np2=$(part_path "$ndev" 2)
                local bg_json="${loop_dir}/fio_bg_${j}.json"
                $TOOL_FIO --name="bg_${j}" --filename="$np2" --ioengine=libaio --direct=1 \
                    --rw=read --bs=128k --iodepth=16 --numjobs=1 --time_based --runtime=86400 \
                    --group_reporting --output-format=json --output="$bg_json" \
                    > "${loop_dir}/fio_bg_${j}.stdout" 2> "${loop_dir}/fio_bg_${j}.stderr" &
                BG_FIO_PIDS="$BG_FIO_PIDS $!"
                bg_fio_logs+=("$bg_json")
            done
        fi

        local fio_target_arg=()
        if [[ "$P2_IO_MODE" == "xfs" ]]; then
            mount_p2_xfs_ready "$p2" "$mnt_p2" "$loop_dir" "$sn" || { log_run "ERROR: Cannot mount $p2 XFS"; return 1; }
            ACTIVE_P2_MNT="$mnt_p2"
            if [[ ! -f "${mnt_p2}/p2_rw_test.dat" ]]; then
                $TOOL_FIO --name="seed_${sn}" --filename="${mnt_p2}/p2_rw_test.dat" --size="$P2_FIO_SIZE" \
                    --ioengine=libaio --direct=1 --rw=write --bs=1M --iodepth=16 --numjobs=1 \
                    --output="${loop_dir}/p2_seed.log" >/dev/null 2>&1 || return 1
            fi
            fio_target_arg=(--filename="${mnt_p2}/p2_rw_test.dat" --size="$P2_FIO_SIZE")
        else
            fio_target_arg=(--filename="$p2")
        fi

        log_run "  Starting FIO on $p2 (mode=$P2_IO_MODE, seq rw 50/50)..."
        $TOOL_FIO --name="target_${dev_name}" "${fio_target_arg[@]}" \
            --ioengine=libaio --direct=1 --rw=rw --rwmixread=50 --bs=128k \
            --iodepth=32 --numjobs=1 --time_based --runtime=86400 \
            --group_reporting --output-format=json \
            --output="${loop_dir}/02_fio_target.json" \
            > "${loop_dir}/02_fio_target.stdout" 2> "${loop_dir}/02_fio_target.stderr" &
        TARGET_FIO_PID=$!
        wait_io_progress "$TARGET_FIO_PID" "$p2" "${loop_dir}/02_io_ready.txt" || return 1
    fi

    if [[ -n "$ps3_path" && -n "$TOOL_PS3CLI" ]]; then
        if $LOCATE_LED || ( $LOCATE_ONCE && ! $LOCATE_DONE ); then
            read -ra _ps3_loc <<< "$ps3_path"
            if $TOOL_PS3CLI "${_ps3_loc[@]}" start locate nolog >/dev/null 2>&1; then
                ACTIVE_LOCATE_SPEC="$ps3_path"
                LOCATE_DONE=true
                log_run "  Locate LED turned ON for $ps3_path (SN=$sn)"
            fi
        fi
    fi

    echo ""
    echo "  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
    echo "  >>> ACTION: PULL DRIVE NOW                               <<<"
    echo "  >>> Device=$dev | SN=$sn | Slot=$pre_slot | Cycle=$loop/$LOOPS"
    echo "  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
    echo ""

    # Wait for physical removal (0 = unlimited manual wait)
    local wait_cnt=0 removed=false max_pull_polls=0
    (( PULL_TIMEOUT > 0 )) && max_pull_polls=$(( PULL_TIMEOUT * 2 ))
    while (( max_pull_polls == 0 || wait_cnt < max_pull_polls )); do
        if [[ ! -d "/sys/block/${dev_name}" ]] || ! find_dev_by_sn "$sn" >/dev/null; then
            removed=true
            break
        fi
        if [[ -n "$ps3_path" && -n "$TOOL_PS3CLI" ]]; then
            local slot_out="" slot_rc=0
            read -ra _ps3_chk <<< "$ps3_path"
            slot_out=$($TOOL_PS3CLI "${_ps3_chk[@]}" show all nolog 2>/dev/null) || slot_rc=$?
            if (( slot_rc == 0 )) && ! grep -qF "$sn" <<< "$slot_out"; then
                removed=true
                break
            elif grep -Eqi "not found|No device|Not Present" <<< "$slot_out"; then
                removed=true
                break
            fi
        fi
        sleep 0.5
        ((wait_cnt++))
        if (( wait_cnt % 120 == 0 )); then
            log_run "  Still waiting for manual pull of SN=$sn (slot=$pre_slot, elapsed=$((wait_cnt / 2))s)..."
        fi
    done

    if ! $removed; then
        log_run "FAIL: Drive SN=$sn did not disappear within ${PULL_TIMEOUT}s"
        return 1
    fi
    log_run "  Drive removal detected (polls=$wait_cnt) at $(date -Is)"

    if [[ -n "$ACTIVE_LOCATE_SPEC" && -n "$TOOL_PS3CLI" ]]; then
        read -ra _ps3_loc_off <<< "$ACTIVE_LOCATE_SPEC"
        $TOOL_PS3CLI "${_ps3_loc_off[@]}" abort locate nolog >/dev/null 2>&1 || :
        ACTIVE_LOCATE_SPEC=""
    fi

    # Stop target FIO and release stale p2 mount
    local p2_io_ok=true
    if [[ -n "$TARGET_FIO_PID" ]]; then
        stop_owned_fio "$TARGET_FIO_PID" "${loop_dir}/02_fio_target_exit.txt"
        TARGET_FIO_PID=""
        p2_io_status=$(check_fio_json "${loop_dir}/02_fio_target.json" "true" || true)
        log_run "  Target FIO status: $p2_io_status"
        [[ "$p2_io_status" == PASS* ]] || p2_io_ok=false
    fi
    if [[ -n "$ACTIVE_P2_MNT" ]]; then
        safe_umount "$ACTIVE_P2_MNT"
        ACTIVE_P2_MNT=""
    fi

    # Dwell >= 30s with live countdown
    log_run "  Waiting ${WAIT_AFTER_PULL}s before reinsertion prompt..."
    local rem
    for ((rem=WAIT_AFTER_PULL; rem>=1; rem--)); do
        printf "\r  [Dwell] Wait before reinsert: %2ds " "$rem"
        sleep 1
    done
    printf "\r  [Dwell] %ss elapsed.                \n" "$WAIT_AFTER_PULL"

    echo ""
    echo "  ************************************************************"
    echo "  *** ACTION: INSERT DRIVE NOW                             ***"
    echo "  *** SN=$sn | Slot=$pre_slot | Cycle=$loop/$LOOPS"
    echo "  ************************************************************"
    echo ""

    # Wait for reinsertion (handles 3260-10i UGood -> set jbod automatically)
    local new_dev="" ins_sec=0 raw_reinsert_state="" jbod_recovered=false
    while (( INSERT_TIMEOUT == 0 || ins_sec < INSERT_TIMEOUT )); do
        new_dev=$(find_dev_by_sn "$sn" || true)
        [[ -n "$new_dev" ]] && break

        if [[ -n "$ps3_path" && -n "$TOOL_PS3CLI" ]]; then
            local slot_out=""
            read -ra _ps3_chk <<< "$ps3_path"
            slot_out=$($TOOL_PS3CLI "${_ps3_chk[@]}" show all nolog 2>/dev/null || true)
            if grep -qF "$sn" <<< "$slot_out"; then
                if grep -Eq '\|[0-9]+:[0-9]+\s*\|[^|]+\|\s*UGood\s*\|' <<< "$slot_out"; then
                    raw_reinsert_state="UGood"
                    log_run "  Controller detected SN=$sn in UGood state; switching back to JBOD..."
                    $TOOL_PS3CLI "${_ps3_chk[@]}" set jbod nolog >> "${loop_dir}/03_reinsert_ps3_jbod.log" 2>&1 || true
                    jbod_recovered=true
                    sleep 2
                    udevadm settle --timeout=15 || true
                    new_dev=$(find_dev_by_sn "$sn" || true)
                    [[ -n "$new_dev" ]] && break
                fi
            fi
        fi

        sleep 2
        ((ins_sec+=2))
        if (( ins_sec % 30 == 0 )); then
            for shost in /sys/class/scsi_host/host*/scan; do
                [[ -w "$shost" ]] && echo "- - -" > "$shost" 2>/dev/null || true
            done
            log_run "  Waiting for SN=$sn reinsertion (elapsed=${ins_sec}s)..."
        fi
    done

    if [[ -z "$new_dev" ]]; then
        log_run "FAIL: Drive SN=$sn not detected after reinsertion (${INSERT_TIMEOUT}s)"
        return 1
    fi
    if $jbod_recovered; then
        printf 'RawReinsertState=%s\nAction=set jbod\n' "$raw_reinsert_state" > "${loop_dir}/03_reinsert_ps3_state.txt"
    fi

    sleep "$WAIT_AFTER_INSERT"
    udevadm settle --timeout=30 || true
    TEST_DEVS[$idx]="$new_dev"
    local new_hctl=$($TOOL_LSBLK -dn -o HCTL "$new_dev" 2>/dev/null | xargs)
    log_run "  Drive re-identified as $new_dev (HCTL=$new_hctl)"

    # Stop optional neighbor FIO and verify zero errors
    local bg_ok=true
    if [[ -n "$BG_FIO_PIDS" ]]; then
        for pid in $BG_FIO_PIDS; do
            kill -0 "$pid" 2>/dev/null || bg_ok=false
            stop_owned_fio "$pid" "${loop_dir}/02_fio_bg_exit.txt"
        done
        BG_FIO_PIDS=""
        for bg_json in "${bg_fio_logs[@]}"; do
            check_fio_json "$bg_json" "false" >> "${loop_dir}/02_fio_bg_checks.txt" 2>&1 || bg_ok=false
        done
    fi

    # Post-insert checks
    local post_json cmp_out overall="PASS" cur_spd="N/A" smart_status="PASS" details=""
    post_json=$(capture_smart_and_parse "$new_dev" "${loop_dir}/03_post" "$RESOLVED_PS3_CTRL" "$sn") || return 1
    cmp_out=$(check_smart_and_speed_delta "${TEST_BASE_JSON[$idx]}" "$post_json" "$EXPECT_SPEED" "$ALLOW_HDD_UNC")
    IFS='|' read -r _spd_smart_res cur_spd smart_status details <<< "$cmp_out"
    [[ "$details" == "None" ]] && details=""
    [[ "$_spd_smart_res" == "PASS" ]] || overall="FAIL"
    if ! $p2_io_ok; then
        overall="FAIL"
        details="${details:+${details};}P2_FIO_No_IO"
    fi
    if ! $bg_ok; then
        overall="FAIL"
        details="${details:+${details};}Neighbor_FIO_Fail"
    fi

    # MD5 check on Partition 1 (per-loop unless --md5-end-only)
    local md5_status="SKIPPED"
    if ! $MD5_END_ONLY; then
        if verify_p1_md5 "$new_dev" "${TEST_MD5_PRE[$idx]}" "${loop_dir}/04_md5_check.txt" "${MNT_ROOT}/p1_chk_${idx}"; then
            md5_status="PASS"
        else
            md5_status="FAIL"
            overall="FAIL"
            details="${details:+${details};}MD5_Fail"
        fi
    fi

    # Verify all initially present disks are still present (esp. OS disk sda and other test drive)
    : > "${loop_dir}/05_all_sd_presence.txt"
    for bsn in "${BASELINE_ALL_SNS[@]}"; do
        if bdev=$(find_dev_by_sn "$bsn"); then
            printf '%s|%s|PRESENT\n' "$bsn" "$bdev" >> "${loop_dir}/05_all_sd_presence.txt"
        else
            printf '%s|MISSING\n' "$bsn" >> "${loop_dir}/05_all_sd_presence.txt"
            overall="FAIL"
            details="${details:+${details};}Missing_${bsn}"
        fi
    done

    # Collect dmesg & BMC SEL for this cycle, and preserve cumulative dmesg timeline
    dmesg > "${loop_dir}/05_dmesg_cycle.log" 2>&1 || true
    {
        echo "=== Cycle $loop Target=$new_dev($sn) ==="
        cat "${loop_dir}/05_dmesg_cycle.log"
    } >> "${OUTPUT_DIR}/all_cycles_dmesg.log"
    grep -Ei "(panic|oops|BUG:|Call Trace|I/O error|hard resetting|NCQ|UNC|Media Error|EXT4-fs error|XFS.*error|blk_update_request)" "${loop_dir}/05_dmesg_cycle.log" > "${loop_dir}/05_dmesg_candidates.log" || true
    if grep -Eqi "(panic|oops|BUG:|Call Trace)" "${loop_dir}/05_dmesg_cycle.log"; then
        overall="FAIL"
        details="${details:+${details};}Kernel_Panic_Oops"
    fi
    $TOOL_IPMITOOL sel elist > "${loop_dir}/05_bmc_sel_after.log" 2>&1 || true

    [[ -n "$details" ]] || details="None"
    RESULT_OVERALL["${idx}_${loop}"]="$overall"
    if [[ "$overall" == "PASS" ]]; then ((TOTAL_PASS++)); else ((TOTAL_FAIL++)); fi

    log_summary "Cycle=$loop/$LOOPS Target=$new_dev($sn) Slot=$pre_slot Speed=$cur_spd MD5=$md5_status SMART=$smart_status Result=$overall Details=$details"
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$loop" "$new_dev" "$new_hctl" "$pre_slot" "$sn" "$model" "$CASE_ID" "$overall" \
        "$cur_spd" "${TEST_BASE_SPEED[$idx]}" "$md5_status" "$smart_status" "$p2_io_status" "$details" >> "$CSV_FILE"
    return 0
}

for ((loop=1; loop<=LOOPS; loop++)); do
    for ((i=0; i<${#TARGET_SNS[@]}; i++)); do
        if ! run_single_cycle "$i" "$loop"; then
            RESULT_OVERALL["${i}_${loop}"]="FAIL"
            ((TOTAL_FAIL++))
            log_summary "Cycle=$loop/$LOOPS Target=${TARGET_SNS[$i]} Result=FAIL Details=Cycle_Aborted"
            exit 1
        fi
    done
done

# ------------------------------------------------------------------------------
# Step 5/8/10: Final End-of-Test MD5, Partition 2 R/W, SMART, dmesg, BMC SEL
# ------------------------------------------------------------------------------
FINAL_DIR="${OUTPUT_DIR}/99_final"
mkdir -p "$FINAL_DIR"
log_run "=== Final Verification & Evidence Collection ==="

FINAL_FAIL=0
for ((i=0; i<${#TARGET_SNS[@]}; i++)); do
    sn="${TARGET_SNS[$i]}"
    dev=$(find_dev_by_sn "$sn" || true)
    if [[ -z "$dev" ]]; then
        log_summary "FINAL SN=$sn MISSING"
        ((FINAL_FAIL++))
        continue
    fi

    # Final MD5 check on p1
    if verify_p1_md5 "$dev" "${TEST_MD5_PRE[$i]}" "${FINAL_DIR}/final_md5_${sn}.txt" "${MNT_ROOT}/final_p1_${i}"; then
        log_summary "FINAL_MD5 SN=$sn PASS"
    else
        log_summary "FINAL_MD5 SN=$sn FAIL"
        ((FINAL_FAIL++))
    fi

    # Final filesystem R/W sanity check on p2 XFS
    if verify_p2_fs_rw "$dev" "${FINAL_DIR}/final_p2_rw_${sn}.txt" "${MNT_ROOT}/final_p2_${i}"; then
        log_summary "FINAL_P2_XFS_RW SN=$sn PASS"
    else
        log_summary "FINAL_P2_XFS_RW SN=$sn FAIL"
        ((FINAL_FAIL++))
    fi

    # Final SMART vs initial baseline
    final_json=$(capture_smart_and_parse "$dev" "${FINAL_DIR}/final_${sn}" "$RESOLVED_PS3_CTRL" "$sn" || echo '{"ok":false}')
    fcmp=$(check_smart_and_speed_delta "${TEST_BASE_JSON[$i]}" "$final_json" "$EXPECT_SPEED" "$ALLOW_HDD_UNC")
    log_summary "FINAL_SMART_SPEED SN=$sn $fcmp"
    [[ "$fcmp" == PASS* ]] || ((FINAL_FAIL++))
done

$TOOL_LSBLK -o NAME,HCTL,FSTYPE,SIZE,MODEL,SERIAL > "${FINAL_DIR}/final_lsblk.txt" 2>&1 || true
fdisk -l > "${FINAL_DIR}/final_fdisk_all.log" 2>&1 || true
dmesg > "${FINAL_DIR}/final_dmesg.log" 2>&1 || true
$TOOL_IPMITOOL sel elist > "${FINAL_DIR}/final_bmc_sel.log" 2>&1 || true
diff -u "${BASE_DIR}/00_initial_bmc_sel.log" "${FINAL_DIR}/final_bmc_sel.log" > "${FINAL_DIR}/final_bmc_sel_delta.diff" 2>&1 || true
if [[ -n "$RESOLVED_PS3_CTRL" && -n "$TOOL_PS3CLI" ]]; then
    $TOOL_PS3CLI "/c${RESOLVED_PS3_CTRL}" "/eall" "/sall" show all nolog > "${FINAL_DIR}/final_ps3cli_all.log" 2>&1 || true
fi

{
    echo "========================================================="
    echo " SATA/SAS HOTPLUG FINAL SUMMARY"
    echo "========================================================="
    echo "Case:             $CASE_ID"
    echo "Targets:          ${TARGET_SNS[*]}"
    echo "Loops per drive:  $LOOPS"
    echo "Cycle PASS:       $TOTAL_PASS"
    echo "Cycle FAIL:       $TOTAL_FAIL"
    echo "Final Check FAIL: $FINAL_FAIL"
    echo "CSV Report:       $CSV_FILE"
    echo "Run Log:          $RUN_LOG"
    echo "Manual Reminder:  Inspect connector/housing physical condition and BMC Web UI alerts."
} | tee "${OUTPUT_DIR}/final_summary.txt"
SUMMARY_WRITTEN=true

if (( TOTAL_FAIL == 0 && FINAL_FAIL == 0 )); then
    exit 0
else
    exit 1
fi
