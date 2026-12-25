#!/bin/bash

set -u
set -o pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
LAT_MEM_BIN="$SCRIPT_DIR/lat_mem_rd"
MLC_BIN="$SCRIPT_DIR/mlc"
LAT_MEM_ARGS=(-P 1 -N 3 2048M 1024)
MLC_IDLE_RANDOM_ARGS=(--latency_matrix -l256)
# 默认使用 quick 档位，便于日常回归；full 档位保留较长采样时长用于完整验证。
QUICK_MLC_SAMPLE_TIME="20"
FULL_MLC_SAMPLE_TIME="120"
MLC_LOADED_LATENCY_ARGS=()
MLC_BUF_SIZE="400000"
MLC_SAMPLE_TIME=""
TMP_FILES=()

CONFIG_LABEL=""
CPU_BIND="0"
LOCAL_NODE=""
REMOTE_NODE=""
FORCE_MAKE=0
RUNTIME_MODE="quick"
RUNTIME_MODE_DESCRIPTION=""

CPU_MODEL=""
MEMORY_MODEL=""
BIOS_VERSION=""
THREAD_COUNT="1"
SOCKET_COUNT="1"
CORES_PER_SOCKET="1"
BW_CPUS="0"
CURRENT_NUMA_STATE="off"
RESULT_DIR=""
CSV_OUTPUT_PATH=""
LAT_CURVE_CSV_PATH=""
MLC_MATRIX_CSV_PATH=""
METADATA_PATH=""
ARCHIVE_PATH=""
CONFIG_SLUG=""
MLC_PERTHREAD_PATH=""

declare -a SUMMARY_ORDER=(
    "mlc_local_access_latency"
    "mlc_remote_access_latency"
    "mlc_seq_full_read_bw"
    "mlc_rand_full_read_bw"
    "mlc_seq_full_write_bw"
    "mlc_rand_full_write_bw"
    "mlc_seq_w7_2r1w_bw_nt_store"
    "mlc_rnd_w7_2r1w_bw_nt_store"
    "mlc_seq_w5_1r1w_bw"
    "mlc_rnd_w5_1r1w_bw"
    "mlc_seq_w2_2w1r_bw"
    "mlc_rnd_w2_2w1r_bw"
    "mlc_remote_seq_full_read_bw"
    "mlc_remote_rand_full_read_bw"
    "mlc_remote_seq_full_write_bw"
    "mlc_remote_rand_full_write_bw"
    "mlc_all_read_mixed_bw"
    "mlc_3r1w_mixed_bw"
    "mlc_2r1w_mixed_bw"
    "mlc_1r1w_mixed_bw"
    "mlc_stream_triad_bw"
    "mlc_local_read_mixed_bw"
    "mlc_remote_read_mixed_bw"
)

declare -A SUMMARY_NAME=()
declare -A SUMMARY_UNIT=()
declare -A SUMMARY_THREAD=()
declare -A SUMMARY_VALUE=()

NUMACTL_H_OUTPUT=""

cleanup() {
    local file
    for file in "${TMP_FILES[@]}"; do
        if [ -n "$file" ] && [ -e "$file" ]; then
            rm -f "$file"
        fi
    done
}

trap cleanup EXIT INT TERM

usage() {
    echo "Usage: $(basename "$0") [OPTIONS]"
    echo
    echo "Default runtime profile: quick (about 5-10 minutes on a typical 2-socket platform)"
    echo "Use --full or -M full when you need the longer validation run."
    echo
    echo "Options:"
    echo " -l CONFIG_LABEL   Optional memory configuration label, e.g. 512G_16DIMM"
    echo " -C CPU_ID         CPU id used by numactl -C for lat_mem_rd (default: 0)"
    echo " -m LOCAL_NODE     Local NUMA node id used by lat_mem_rd / summary"
    echo " -r REMOTE_NODE    Remote NUMA node id used by lat_mem_rd / summary"
    echo " -M MODE           Runtime profile: quick (default) or full"
    echo " --quick           Alias of -M quick"
    echo " --full            Alias of -M full"
    echo " -f                Force 'make' in current directory before running tests"
    echo " -h                Show this help message"
}

trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

get_lscpu_value() {
    local keys="$1"

    lscpu | awk -F: -v keys="$keys" '
        BEGIN {
            split(keys, arr, /\|/)
        }
        {
            label = $1
            gsub(/^[ \t]+|[ \t]+$/, "", label)
            for (i in arr) {
                if (label == arr[i]) {
                    value = $2
                    gsub(/^[ \t]+|[ \t]+$/, "", value)
                    print value
                    exit
                }
            }
        }
    '
}

csv_escape() {
    local value="$1"
    value="${value//\"/\"\"}"
    printf '%s' "$value"
}

sanitize_filename_component() {
    printf '%s' "$1" | tr ' /:' '___' | tr -cd '[:alnum:]_.-'
}

require_command() {
    local cmd="$1"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "error: required command '$cmd' is not available"
        exit 1
    fi
}

resolve_requested_runtime_options() {
    local -a normalized_args=()
    local opt

    mapfile -t normalized_args < <(normalize_long_options "$@")
    OPTIND=1

    while getopts ":l:C:m:r:fM:h" opt "${normalized_args[@]}"; do
        case "$opt" in
            l)
                CONFIG_LABEL="$OPTARG"
                ;;
            C)
                CPU_BIND="$OPTARG"
                ;;
            m)
                LOCAL_NODE="$OPTARG"
                ;;
            r)
                REMOTE_NODE="$OPTARG"
                ;;
            M)
                RUNTIME_MODE="${OPTARG,,}"
                ;;
            f)
                FORCE_MAKE=1
                ;;
            h)
                usage
                exit 0
                ;;
            :)
                echo "error: option -$OPTARG requires an argument"
                usage
                exit 1
                ;;
            \?)
                echo "error: unknown option -$OPTARG"
                usage
                exit 1
                ;;
        esac
    done

    configure_runtime_profile
}

normalize_long_options() {
    local arg
    local -a normalized_args=()

    for arg in "$@"; do
        case "$arg" in
            --quick)
                normalized_args+=("-M" "quick")
                ;;
            --full)
                normalized_args+=("-M" "full")
                ;;
            --mode=*)
                normalized_args+=("-M" "${arg#*=}")
                ;;
            --mode)
                normalized_args+=("-M")
                ;;
            --help)
                normalized_args+=("-h")
                ;;
            *)
                normalized_args+=("$arg")
                ;;
        esac
    done

    printf '%s\n' "${normalized_args[@]}"
}

configure_runtime_profile() {
    case "$RUNTIME_MODE" in
        quick)
            MLC_SAMPLE_TIME="$QUICK_MLC_SAMPLE_TIME"
            RUNTIME_MODE_DESCRIPTION="quick profile, loaded-latency sample time ${MLC_SAMPLE_TIME}s, expected total runtime about 5-10 minutes"
            ;;
        full)
            MLC_SAMPLE_TIME="$FULL_MLC_SAMPLE_TIME"
            RUNTIME_MODE_DESCRIPTION="full profile, loaded-latency sample time ${MLC_SAMPLE_TIME}s, expected total runtime usually 30+ minutes"
            ;;
        *)
            echo "error: unsupported runtime profile '$RUNTIME_MODE' (expected: quick or full)"
            usage
            exit 1
            ;;
    esac

    MLC_LOADED_LATENCY_ARGS=(-d0 "-t$MLC_SAMPLE_TIME" -T)
}

collect_system_metadata() {
    local dimm_count total_memory_gib

    CPU_MODEL=$(trim "$(get_lscpu_value 'Model name|型号名称|BIOS Model name')")
    BIOS_VERSION=$(trim "$(dmidecode -s bios-version 2>/dev/null | head -n 1)")
    THREAD_COUNT=$(nproc --all 2>/dev/null || getconf _NPROCESSORS_ONLN)
    SOCKET_COUNT=$(trim "$(get_lscpu_value 'Socket(s)|座')")
    CORES_PER_SOCKET=$(trim "$(get_lscpu_value 'Core(s) per socket|每个座的核数')")

    MEMORY_MODEL=$(dmidecode -t memory 2>/dev/null | awk -F: '
        /Part Number:/ {
            value = $2
            gsub(/^[ \t]+|[ \t]+$/, "", value)
            if (value != "" && value !~ /NO DIMM/i) {
                seen[value] = 1
            }
        }
        END {
            first = 1
            for (item in seen) {
                if (!first) {
                    printf "/"
                }
                printf "%s", item
                first = 0
            }
        }
    ')

    if [ -z "$MEMORY_MODEL" ]; then
        MEMORY_MODEL="unknown"
    fi

    dimm_count=$(dmidecode -t 17 2>/dev/null | awk -F: '
        /^Memory Device$/ {
            in_device = 1
            next
        }

        in_device && /Size:/ {
            value = $2
            gsub(/^[ \t]+|[ \t]+$/, "", value)
            if (value != "" && value !~ /No Module Installed/i && value !~ /Not Installed/i) {
                count++
            }
            in_device = 0
        }

        END {
            print count + 0
        }
    ')

    total_memory_gib=$(awk '/MemTotal:/ {printf "%.0f", $2 / 1024 / 1024}' /proc/meminfo)
    if [ -z "$CONFIG_LABEL" ]; then
        CONFIG_LABEL="${total_memory_gib}G_${dimm_count}DIMM"
    fi

    if ! [[ "$SOCKET_COUNT" =~ ^[0-9]+$ ]] || [ "$SOCKET_COUNT" -lt 1 ]; then
        SOCKET_COUNT="1"
    fi

    if ! [[ "$CORES_PER_SOCKET" =~ ^[0-9]+$ ]] || [ "$CORES_PER_SOCKET" -lt 1 ]; then
        CORES_PER_SOCKET=$(( THREAD_COUNT / SOCKET_COUNT / 2 ))
    fi

    if ! [[ "$CORES_PER_SOCKET" =~ ^[0-9]+$ ]] || [ "$CORES_PER_SOCKET" -lt 1 ]; then
        CORES_PER_SOCKET="$THREAD_COUNT"
    fi

    BW_CPUS=$((CORES_PER_SOCKET - 1))
}

detect_numa_layout() {
    local numa_nodes
    local -a memory_nodes=()
    local node
    local best_remote_node=""
    local best_remote_distance="-1"
    local candidate_distance=""

    if ! NUMACTL_H_OUTPUT=$(numactl -H); then
        echo "error: failed to collect numactl -H output"
        exit 1
    fi

    numa_nodes=$(get_lscpu_value 'NUMA node(s)|NUMA 节点')
    if [ -n "$numa_nodes" ] && [ "$numa_nodes" -gt 1 ]; then
        CURRENT_NUMA_STATE="on"
    else
        CURRENT_NUMA_STATE="off"
    fi

    mapfile -t memory_nodes < <(printf '%s\n' "$NUMACTL_H_OUTPUT" | awk '/^node [0-9]+ size:/ {if ($4 + 0 > 0) print $2}')
    if [ "${#memory_nodes[@]}" -eq 0 ]; then
        memory_nodes=(0)
    fi

    if [ -z "$LOCAL_NODE" ]; then
        LOCAL_NODE="${memory_nodes[0]}"
    fi

    if [ -z "$REMOTE_NODE" ]; then
        for node in "${memory_nodes[@]}"; do
            if [ "$node" != "$LOCAL_NODE" ]; then
                candidate_distance=$(printf '%s\n' "$NUMACTL_H_OUTPUT" | awk -v src="$LOCAL_NODE" -v dst="$node" '
                    $1 == src ":" {
                        for (i = 2; i <= NF; i++) {
                            if ((i - 2) == dst) {
                                print $i
                                exit
                            }
                        }
                    }
                ')

                if [[ "$candidate_distance" =~ ^[0-9]+$ ]] && [ "$candidate_distance" -gt "$best_remote_distance" ]; then
                    best_remote_distance="$candidate_distance"
                    best_remote_node="$node"
                fi
            fi
        done

        if [ -n "$best_remote_node" ]; then
            REMOTE_NODE="$best_remote_node"
        fi
    fi
}

prepare_output_paths() {
    local timestamp

    CONFIG_SLUG=$(sanitize_filename_component "$CONFIG_LABEL")
    if [ -z "$CONFIG_SLUG" ]; then
        CONFIG_SLUG="memory_config"
    fi

    timestamp=$(date +%Y%m%d_%H%M%S)
    RESULT_DIR="$SCRIPT_DIR/latency_mlc_${CONFIG_SLUG}_${timestamp}"
    mkdir -p "$RESULT_DIR/raw"

    CSV_OUTPUT_PATH="$RESULT_DIR/summary_${CONFIG_SLUG}.csv"
    LAT_CURVE_CSV_PATH="$RESULT_DIR/lat_mem_curve_${CONFIG_SLUG}.csv"
    MLC_MATRIX_CSV_PATH="$RESULT_DIR/mlc_matrix_${CONFIG_SLUG}.csv"
    METADATA_PATH="$RESULT_DIR/metadata.txt"
    ARCHIVE_PATH="$SCRIPT_DIR/latency_mlc_${CONFIG_SLUG}_${timestamp}.tar.gz"
    MLC_PERTHREAD_PATH="$RESULT_DIR/raw/dram_perthread.txt"
}

write_metadata_files() {
    {
        echo "CPU_MODEL=$CPU_MODEL"
        echo "MEMORY_MODEL=$MEMORY_MODEL"
        echo "BIOS_VERSION=$BIOS_VERSION"
        echo "CONFIG_LABEL=$CONFIG_LABEL"
        echo "THREAD_COUNT=$THREAD_COUNT"
        echo "CURRENT_NUMA_STATE=$CURRENT_NUMA_STATE"
        echo "CPU_BIND=$CPU_BIND"
        echo "LOCAL_NODE=$LOCAL_NODE"
        echo "REMOTE_NODE=${REMOTE_NODE:-N/A}"
        echo "SCRIPT_DIR=$SCRIPT_DIR"
        echo "RESULT_DIR=$RESULT_DIR"
        echo
        echo "===== lscpu ====="
        lscpu
        echo
        echo "===== numactl -H ====="
        printf '%s\n' "$NUMACTL_H_OUTPUT"
        echo
        echo "===== dmidecode -t memory ====="
        dmidecode -t memory 2>/dev/null
        echo
        echo "===== dmidecode -t bios ====="
        dmidecode -t bios 2>/dev/null
    } >"$METADATA_PATH"
}

init_summary_template() {
    SUMMARY_NAME["mlc_local_access_latency"]="MLC-Local Access Latency"
    SUMMARY_NAME["mlc_remote_access_latency"]="MLC-Remote Access Latency"
    SUMMARY_NAME["mlc_seq_full_read_bw"]="MLC-Sequential Full Read Bandwidth"
    SUMMARY_NAME["mlc_rand_full_read_bw"]="MLC-Random Full Read Bandwidth"
    SUMMARY_NAME["mlc_seq_full_write_bw"]="MLC-Sequential Full Write Bandwidth"
    SUMMARY_NAME["mlc_rand_full_write_bw"]="MLC-Random Full Write Bandwidth"
    SUMMARY_NAME["mlc_seq_w7_2r1w_bw_nt_store"]="MLC-seq_W7-Sequential 2R1W Bandwidth (Non-temporal Store)"
    SUMMARY_NAME["mlc_rnd_w7_2r1w_bw_nt_store"]="MLC-rnd_W7-Random 2R1W Bandwidth (Non-temporal Store)"
    SUMMARY_NAME["mlc_seq_w5_1r1w_bw"]="MLC-seq_W5-Sequential 1R1W Bandwidth"
    SUMMARY_NAME["mlc_rnd_w5_1r1w_bw"]="MLC-rnd_W5-Random 1R1W Bandwidth"
    SUMMARY_NAME["mlc_seq_w2_2w1r_bw"]="MLC-seq_W2-Sequential 2W1R Bandwidth"
    SUMMARY_NAME["mlc_rnd_w2_2w1r_bw"]="MLC-rnd_W2-Random 2W1R Bandwidth"
    SUMMARY_NAME["mlc_remote_seq_full_read_bw"]="MLC-Remote Sequential Full Read Bandwidth"
    SUMMARY_NAME["mlc_remote_rand_full_read_bw"]="MLC-Remote Random Full Read Bandwidth"
    SUMMARY_NAME["mlc_remote_seq_full_write_bw"]="MLC-Remote Sequential Full Write Bandwidth"
    SUMMARY_NAME["mlc_remote_rand_full_write_bw"]="MLC-Remote Random Full Write Bandwidth"
    SUMMARY_NAME["mlc_all_read_mixed_bw"]="MLC-All Read Bandwidth (Random/Sequential Mixed)"
    SUMMARY_NAME["mlc_3r1w_mixed_bw"]="MLC-3R1W Bandwidth (Random/Sequential Mixed)"
    SUMMARY_NAME["mlc_2r1w_mixed_bw"]="MLC-2R1W Bandwidth (Random/Sequential Mixed)"
    SUMMARY_NAME["mlc_1r1w_mixed_bw"]="MLC-1R1W Bandwidth (Random/Sequential Mixed)"
    SUMMARY_NAME["mlc_stream_triad_bw"]="MLC-Stream-triad Bandwidth"
    SUMMARY_NAME["mlc_local_read_mixed_bw"]="MLC-Local Read Bandwidth (Random/Sequential Mixed)"
    SUMMARY_NAME["mlc_remote_read_mixed_bw"]="MLC-Remote Read Bandwidth (Random/Sequential Mixed)"
    SUMMARY_UNIT["mlc_local_access_latency"]="ns"
    SUMMARY_UNIT["mlc_remote_access_latency"]="ns"
    SUMMARY_UNIT["mlc_seq_full_read_bw"]="MB/S"
    SUMMARY_UNIT["mlc_rand_full_read_bw"]="MB/S"
    SUMMARY_UNIT["mlc_seq_full_write_bw"]="MB/S"
    SUMMARY_UNIT["mlc_rand_full_write_bw"]="MB/S"
    SUMMARY_UNIT["mlc_seq_w7_2r1w_bw_nt_store"]="MB/S"
    SUMMARY_UNIT["mlc_rnd_w7_2r1w_bw_nt_store"]="MB/S"
    SUMMARY_UNIT["mlc_seq_w5_1r1w_bw"]="MB/S"
    SUMMARY_UNIT["mlc_rnd_w5_1r1w_bw"]="MB/S"
    SUMMARY_UNIT["mlc_seq_w2_2w1r_bw"]="MB/S"
    SUMMARY_UNIT["mlc_rnd_w2_2w1r_bw"]="MB/S"
    SUMMARY_UNIT["mlc_remote_seq_full_read_bw"]="MB/S"
    SUMMARY_UNIT["mlc_remote_rand_full_read_bw"]="MB/S"
    SUMMARY_UNIT["mlc_remote_seq_full_write_bw"]="MB/S"
    SUMMARY_UNIT["mlc_remote_rand_full_write_bw"]="MB/S"
    SUMMARY_UNIT["mlc_all_read_mixed_bw"]="MB/S"
    SUMMARY_UNIT["mlc_3r1w_mixed_bw"]="MB/S"
    SUMMARY_UNIT["mlc_2r1w_mixed_bw"]="MB/S"
    SUMMARY_UNIT["mlc_1r1w_mixed_bw"]="MB/S"
    SUMMARY_UNIT["mlc_stream_triad_bw"]="MB/S"
    SUMMARY_UNIT["mlc_local_read_mixed_bw"]="MB/S"
    SUMMARY_UNIT["mlc_remote_read_mixed_bw"]="MB/S"
    local key
    for key in "${SUMMARY_ORDER[@]}"; do
        SUMMARY_THREAD["$key"]="$THREAD_COUNT"
        SUMMARY_VALUE["$key"]=""
    done
}

append_numactl_h_block_to_summary_csv() {
    local line

    printf '"","","",""\n' >>"$CSV_OUTPUT_PATH"
    printf '"===== numactl -H =====","","",""\n' >>"$CSV_OUTPUT_PATH"

    while IFS= read -r line; do
        printf '"numactl -H","","","%s"\n' "$(csv_escape "$line")" >>"$CSV_OUTPUT_PATH"
    done <<<"$NUMACTL_H_OUTPUT"
}

append_mlc_latency_matrix_block_to_summary_csv() {
    local matrix_output_file="$RESULT_DIR/raw/mlc_latency_matrix.log"

    if [ ! -f "$matrix_output_file" ]; then
        return 0
    fi

    if ! awk '
        BEGIN {
            in_matrix = 0
            printed_header = 0
        }

        /^Numa node([[:space:]]+[0-9]+)+[[:space:]]*$/ {
            in_matrix = 1
            if (!printed_header) {
                print "\"\",\"\",\"\",\"\""
                print "\"MLC-Access Latency\",\"\",\"\",\"\""
                printed_header = 1
            }

            printf "\"Numa node\""
            for (i = 3; i <= NF; i++) {
                printf ",\"%s\"", $i
            }
            printf "\n"
            next
        }

        in_matrix && /^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            printf "\"%s\"", $1
            for (i = 2; i <= NF; i++) {
                printf ",\"%s\"", $i
            }
            printf "\n"
            next
        }

        in_matrix && !/^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            in_matrix = 0
        }
    ' "$matrix_output_file" >>"$CSV_OUTPUT_PATH"; then
        echo "warning: failed to append MLC latency matrix block to summary csv"
    fi
}

write_summary_csv() {
    local key

    {
        printf '"Benchmark Name","Thread Count","Unit","Value"\n'
        for key in "${SUMMARY_ORDER[@]}"; do
            printf '"%s","%s","%s","%s"\n' \
                "$(csv_escape "${SUMMARY_NAME[$key]}")" \
                "$(csv_escape "${SUMMARY_THREAD[$key]}")" \
                "$(csv_escape "${SUMMARY_UNIT[$key]}")" \
                "$(csv_escape "${SUMMARY_VALUE[$key]}")"
        done
    } >"$CSV_OUTPUT_PATH"

    append_mlc_latency_matrix_block_to_summary_csv
    append_numactl_h_block_to_summary_csv
}

init_csv_outputs() {
    {
        printf '"Config Label","Test Item","Access Size","Access Size (bytes)","Latency (ns)"\n'
    } >"$LAT_CURVE_CSV_PATH"

    {
        printf '"Config Label","Test Item","Source NUMA Node","Target NUMA Node","Value","Unit"\n'
    } >"$MLC_MATRIX_CSV_PATH"
}

set_summary_value_by_key() {
    local metric_key="$1"
    local value="$2"

    SUMMARY_VALUE["$metric_key"]="$value"
}

run_logged_command() {
    local output_file="$1"
    shift

    echo "Command: $*"
    if ! (
        cd "$SCRIPT_DIR" &&
        "$@"
    ) 2>&1 | tee "$output_file"; then
        return 1
    fi

    return 0
}

compile_test_tools_if_needed() {
    if [ -f "$SCRIPT_DIR/Makefile" ] || [ -f "$SCRIPT_DIR/makefile" ]; then
        if [ "$FORCE_MAKE" -eq 1 ]; then
            echo "Running make in $SCRIPT_DIR"
            if ! run_logged_command "$RESULT_DIR/raw/make.log" make; then
                echo "error: make failed in $SCRIPT_DIR"
                exit 1
            fi
            return 0
        fi

        echo "Makefile detected in $SCRIPT_DIR"
        echo "warning: current script will use existing binaries by default"
        echo "warning: if you want the same flow as manual 'make', rerun with option -f"
        return 0
    fi

    if [ "$FORCE_MAKE" -eq 1 ]; then
        echo "error: option -f was set but no Makefile was found in $SCRIPT_DIR"
        exit 1
    fi

    echo "warning: Makefile not found in $SCRIPT_DIR, skip build and use existing binaries"
}

ensure_test_binaries() {
    if [ ! -x "$LAT_MEM_BIN" ] && [ ! -f "$LAT_MEM_BIN" ]; then
        echo "error: lat_mem_rd not found in $SCRIPT_DIR"
        exit 1
    fi
    chmod +x "$LAT_MEM_BIN"

    if [ ! -x "$MLC_BIN" ] && [ ! -f "$MLC_BIN" ]; then
        echo "error: mlc not found in $SCRIPT_DIR"
        exit 1
    fi
    chmod +x "$MLC_BIN"
}

extract_lat_mem_curve_and_summary() {
    local scenario_label="$1"
    local output_file="$2"
    local summary_tmp
    local max_size
    local max_latency

    summary_tmp=$(mktemp "$SCRIPT_DIR/lat_mem_summary.XXXXXX.tmp")
    TMP_FILES+=("$summary_tmp")

    if ! awk \
        -v config_label="$CONFIG_LABEL" \
        -v scenario_label="$scenario_label" \
        -v csv_path="$LAT_CURVE_CSV_PATH" '
        function size_to_bytes(raw, text, number_part, unit_part) {
            text = raw
            if (text ~ /^[0-9]+(\.[0-9]+)?$/) {
                return text + 0
            }

            number_part = text
            gsub(/[A-Za-z]/, "", number_part)
            unit_part = substr(text, length(number_part) + 1)

            if (number_part == "") {
                return 0
            }

            if (unit_part == "K" || unit_part == "KB" || unit_part == "k" || unit_part == "kB") {
                return number_part * 1024
            }
            if (unit_part == "M" || unit_part == "MB" || unit_part == "m" || unit_part == "mB") {
                return number_part * 1024 * 1024
            }
            if (unit_part == "G" || unit_part == "GB" || unit_part == "g" || unit_part == "gB") {
                return number_part * 1024 * 1024 * 1024
            }

            return number_part + 0
        }

        /^[[:space:]]*[0-9]+(\.[0-9]+)?[[:space:]]+[0-9]+(\.[0-9]+)?([[:space:]]|$)/ {
            size_raw = $1
            latency = $2
            size_bytes = size_to_bytes(size_raw)
            found = 1

            printf "\"%s\",\"%s\",\"%s\",\"%.0f\",\"%s\"\n", \
                config_label, scenario_label, size_raw, size_bytes, latency >> csv_path

            if (size_bytes >= max_size_bytes) {
                max_size_bytes = size_bytes
                max_size_raw = size_raw
                max_latency = latency
            }
        }

        END {
            if (!found) {
                exit 1
            }
            printf "%s\t%s\n", max_size_raw, max_latency
        }
    ' "$output_file" >"$summary_tmp"; then
        echo "error: failed to parse lat_mem_rd output for $scenario_label"
        exit 1
    fi

    IFS=$'\t' read -r max_size max_latency <"$summary_tmp"
    echo "lat_mem_rd ${scenario_label} summary: size=${max_size}, latency=${max_latency}ns"
}

run_lat_mem_rd_test() {
    local scenario_key="$1"
    local target_node="$2"
    local scenario_label="$3"
    local output_file="$RESULT_DIR/raw/lat_mem_rd_${scenario_key}.log"

    echo "========================================"
    echo "Running lat_mem_rd: $scenario_label"
    echo "========================================"

    if ! run_logged_command "$output_file" \
        numactl -C "$CPU_BIND" -m "$target_node" "$LAT_MEM_BIN" "${LAT_MEM_ARGS[@]}"; then
        echo "error: lat_mem_rd failed for $scenario_label"
        exit 1
    fi

    extract_lat_mem_curve_and_summary "$scenario_label" "$output_file"
}

parse_mlc_matrix_output() {
    local output_file="$1"
    local summary_tmp
    local local_latency
    local remote_latency

    summary_tmp=$(mktemp "$SCRIPT_DIR/mlc_matrix_summary.XXXXXX.tmp")
    TMP_FILES+=("$summary_tmp")

    if ! awk \
        -v config_label="$CONFIG_LABEL" \
        -v csv_path="$MLC_MATRIX_CSV_PATH" \
        -v local_node="$LOCAL_NODE" \
        -v remote_node="$REMOTE_NODE" '
        /^Numa node([[:space:]]+[0-9]+)+[[:space:]]*$/ {
            delete columns
            column_count = 0
            for (i = 3; i <= NF; i++) {
                columns[++column_count] = $i
            }
            capture_matrix = 1
            next
        }

        capture_matrix && /^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            source_node = $1
            found = 1
            for (i = 2; i <= NF && (i - 1) <= column_count; i++) {
                target_node = columns[i - 1]
                value = $i
                printf "\"%s\",\"MLC -- latency_matrix\",\"%s\",\"%s\",\"%s\",\"ns\"\n", \
                    config_label, source_node, target_node, value >> csv_path

                if (source_node == local_node && target_node == local_node) {
                    local_value = value
                }
                if (remote_node != "" && source_node == local_node && target_node == remote_node) {
                    remote_value = value
                }
            }
            next
        }

        capture_matrix && found && !/^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            capture_matrix = 0
        }

        END {
            if (!found) {
                exit 1
            }
            printf "%s\t%s\n", local_value, remote_value
        }
    ' "$output_file" >"$summary_tmp"; then
        echo "error: failed to parse mlc --latency_matrix output"
        exit 1
    fi

    IFS=$'\t' read -r local_latency remote_latency <"$summary_tmp"

    if [ -n "$local_latency" ]; then
        set_summary_value_by_key "mlc_local_access_latency" "$local_latency"
    fi

    if [ -n "$remote_latency" ]; then
        set_summary_value_by_key "mlc_remote_access_latency" "$remote_latency"
    fi
}

parse_mlc_numa_matrix_output() {
    local output_file="$1"
    local test_item="$2"
    local unit="$3"
    local local_metric_key="${4:-}"
    local remote_metric_key="${5:-}"
    local summary_tmp
    local local_value
    local remote_value

    summary_tmp=$(mktemp "$SCRIPT_DIR/mlc_matrix_summary.XXXXXX.tmp")
    TMP_FILES+=("$summary_tmp")

    if ! awk \
        -v config_label="$CONFIG_LABEL" \
        -v csv_path="$MLC_MATRIX_CSV_PATH" \
        -v test_item="$test_item" \
        -v unit="$unit" \
        -v local_node="$LOCAL_NODE" \
        -v remote_node="$REMOTE_NODE" '
        /^Numa node([[:space:]]+[0-9]+)+[[:space:]]*$/ {
            delete columns
            column_count = 0
            for (i = 3; i <= NF; i++) {
                columns[++column_count] = $i
            }
            capture_matrix = 1
            next
        }

        capture_matrix && /^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            source_node = $1
            found = 1
            for (i = 2; i <= NF && (i - 1) <= column_count; i++) {
                target_node = columns[i - 1]
                value = $i
                printf "\"%s\",\"%s\",\"%s\",\"%s\",\"%s\",\"%s\"\n", \
                    config_label, test_item, source_node, target_node, value, unit >> csv_path

                if (source_node == local_node && target_node == local_node) {
                    local_value = value
                }
                if (remote_node != "" && source_node == local_node && target_node == remote_node) {
                    remote_value = value
                }
            }
            next
        }

        capture_matrix && found && !/^[[:space:]]*[0-9]+([[:space:]]+[0-9.]+)+[[:space:]]*$/ {
            capture_matrix = 0
        }

        END {
            if (!found) {
                exit 1
            }
            printf "%s\t%s\n", local_value, remote_value
        }
    ' "$output_file" >"$summary_tmp"; then
        echo "error: failed to parse $test_item output"
        exit 1
    fi

    IFS=$'\t' read -r local_value remote_value <"$summary_tmp"

    if [ -n "$local_metric_key" ] && [ -n "$local_value" ]; then
        set_summary_value_by_key "$local_metric_key" "$local_value"
    fi

    if [ -n "$remote_metric_key" ] && [ -n "$remote_value" ]; then
        set_summary_value_by_key "$remote_metric_key" "$remote_value"
    fi
}

run_mlc_latency_matrix_test() {
    local output_file="$RESULT_DIR/raw/mlc_latency_matrix.log"

    echo "========================================"
    echo "Running MLC: latency_matrix"
    echo "========================================"

    if ! run_logged_command "$output_file" "$MLC_BIN" --latency_matrix; then
        echo "error: mlc --latency_matrix failed"
        exit 1
    fi

    parse_mlc_matrix_output "$output_file"
}

run_mlc_idle_random_latency_test() {
    local output_file="$RESULT_DIR/raw/mlc_latency_matrix_l256.log"

    echo "========================================"
    echo "Running MLC: latency_matrix -l256"
    echo "========================================"

    if ! run_logged_command "$output_file" "$MLC_BIN" "${MLC_IDLE_RANDOM_ARGS[@]}"; then
        echo "error: mlc --latency_matrix -l256 failed"
        exit 1
    fi

    parse_mlc_numa_matrix_output "$output_file" "MLC --latency_matrix -l256" "ns"
}

build_mlc_cpu_range_pair() {
    local mode="$1"
    local first_range=""
    local second_range=""

    if [ "$BW_CPUS" -lt 0 ]; then
        echo "error: invalid CPU layout for MLC bandwidth tests"
        exit 1
    fi

    case "$mode" in
        local)
            # Match Mem_perf_test_V15.sh:
            #   first half physical cores -> local access
            #   second half physical cores -> local access
            first_range="0-$BW_CPUS"
            second_range="${CORES_PER_SOCKET}-$((CORES_PER_SOCKET + BW_CPUS))"
            ;;
        remote)
            # Match Mem_perf_test_V15.sh remote pattern:
            #   second half physical cores access the first half DRAM path
            first_range="${CORES_PER_SOCKET}-$((CORES_PER_SOCKET + BW_CPUS))"
            second_range="0-$BW_CPUS"
            ;;
        *)
            echo "error: unsupported MLC cpu range mode: $mode"
            exit 1
            ;;
    esac

    printf '%s\t%s\n' "$first_range" "$second_range"
}

write_mlc_perthread_file() {
    local cpu_range_mode="$1"
    local traffic_type="$2"
    local access_pattern="$3"
    local ranges
    local first_range
    local second_range

    ranges=$(build_mlc_cpu_range_pair "$cpu_range_mode")
    IFS=$'\t' read -r first_range second_range <<<"$ranges"

    {
        printf '%s %s %s %s dram\n' "$first_range" "$traffic_type" "$access_pattern" "$MLC_BUF_SIZE"
        printf '%s %s %s %s dram\n' "$second_range" "$traffic_type" "$access_pattern" "$MLC_BUF_SIZE"
    } >"$MLC_PERTHREAD_PATH"
}

append_mlc_loaded_latency_row() {
    local test_item="$1"
    local source_node="$2"
    local target_node="$3"
    local value="$4"

    printf '"%s","%s","%s","%s","%s","MB/S"\n' \
        "$(csv_escape "$CONFIG_LABEL")" \
        "$(csv_escape "$test_item")" \
        "$(csv_escape "$source_node")" \
        "$(csv_escape "$target_node")" \
        "$(csv_escape "$value")" >>"$MLC_MATRIX_CSV_PATH"
}

run_mlc_loaded_latency_profile_test() {
    local scenario_key="$1"
    local summary_label="$2"
    local summary_key="$3"
    local cpu_range_mode="$4"
    local traffic_type="$5"
    local access_pattern="$6"
    local output_file="$RESULT_DIR/raw/mlc_${scenario_key}.log"
    local source_node_label
    local target_node_label
    local parsed_value

    echo "========================================"
    echo "Running MLC: $summary_label"
    echo "========================================"

    write_mlc_perthread_file "$cpu_range_mode" "$traffic_type" "$access_pattern"

    if ! run_logged_command "$output_file" \
        "$MLC_BIN" --loaded_latency -d0 "-o$MLC_PERTHREAD_PATH" "-t$MLC_SAMPLE_TIME" -T; then
        echo "error: mlc --loaded_latency failed for $summary_label"
        exit 1
    fi

    parse_mlc_loaded_latency_bandwidth_output "$output_file" "$summary_key" "$summary_label"
    parsed_value="${SUMMARY_VALUE[$summary_key]}"

    if [ "$cpu_range_mode" = "remote" ]; then
        source_node_label="$REMOTE_NODE"
        target_node_label="$LOCAL_NODE"
    else
        source_node_label="$LOCAL_NODE"
        target_node_label="$LOCAL_NODE"
    fi

    if [ -n "$parsed_value" ]; then
        append_mlc_loaded_latency_row "$summary_label" "$source_node_label" "$target_node_label" "$parsed_value"
    fi
}

run_mlc_loaded_latency_profile_suite() {
    run_mlc_loaded_latency_profile_test \
        "loaded_latency_seq_full_read" \
        "MLC --loaded_latency seq full read" \
        "mlc_seq_full_read_bw" \
        "local" \
        "R" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_rand_full_read" \
        "MLC --loaded_latency rand full read" \
        "mlc_rand_full_read_bw" \
        "local" \
        "R" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_seq_full_write" \
        "MLC --loaded_latency seq full write" \
        "mlc_seq_full_write_bw" \
        "local" \
        "W6" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_rand_full_write" \
        "MLC --loaded_latency rand full write" \
        "mlc_rand_full_write_bw" \
        "local" \
        "W6" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_seq_w7_2r1w" \
        "MLC --loaded_latency seq W7 2R1W" \
        "mlc_seq_w7_2r1w_bw_nt_store" \
        "local" \
        "W7" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_rand_w7_2r1w" \
        "MLC --loaded_latency rand W7 2R1W" \
        "mlc_rnd_w7_2r1w_bw_nt_store" \
        "local" \
        "W7" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_seq_w5_1r1w" \
        "MLC --loaded_latency seq W5 1R1W" \
        "mlc_seq_w5_1r1w_bw" \
        "local" \
        "W5" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_rand_w5_1r1w" \
        "MLC --loaded_latency rand W5 1R1W" \
        "mlc_rnd_w5_1r1w_bw" \
        "local" \
        "W5" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_seq_w2_2w1r" \
        "MLC --loaded_latency seq W2 2W1R" \
        "mlc_seq_w2_2w1r_bw" \
        "local" \
        "W2" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_rand_w2_2w1r" \
        "MLC --loaded_latency rand W2 2W1R" \
        "mlc_rnd_w2_2w1r_bw" \
        "local" \
        "W2" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_remote_seq_full_read" \
        "MLC --loaded_latency remote seq full read" \
        "mlc_remote_seq_full_read_bw" \
        "remote" \
        "R" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_remote_rand_full_read" \
        "MLC --loaded_latency remote rand full read" \
        "mlc_remote_rand_full_read_bw" \
        "remote" \
        "R" \
        "rand"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_remote_seq_full_write" \
        "MLC --loaded_latency remote seq full write" \
        "mlc_remote_seq_full_write_bw" \
        "remote" \
        "W6" \
        "seq"

    run_mlc_loaded_latency_profile_test \
        "loaded_latency_remote_rand_full_write" \
        "MLC --loaded_latency remote rand full write" \
        "mlc_remote_rand_full_write_bw" \
        "remote" \
        "W6" \
        "rand"
}

parse_mlc_loaded_latency_bandwidth_output() {
    local output_file="$1"
    local summary_key="$2"
    local summary_label="$3"
    local summary_tmp
    local max_bandwidth
    local peak_delay
    local peak_latency

    summary_tmp=$(mktemp "$SCRIPT_DIR/mlc_loaded_latency_summary.XXXXXX.tmp")
    TMP_FILES+=("$summary_tmp")

    if ! awk '
        /^[[:space:]]*[0-9]+[[:space:]]+[0-9]+(\.[0-9]+)?[[:space:]]+[0-9]+(\.[0-9]+)?[[:space:]]*$/ {
            found = 1
            delay = $1
            latency = $2
            bandwidth = $3
            if ((bandwidth + 0) >= (max_bandwidth + 0)) {
                max_bandwidth = bandwidth
                peak_delay = delay
                peak_latency = latency
            }
        }
        END {
            if (!found) {
                exit 1
            }
            printf "%s\t%s\t%s\n", max_bandwidth, peak_delay, peak_latency
        }
    ' "$output_file" >"$summary_tmp"; then
        echo "error: failed to parse mlc --loaded_latency output for $summary_label"
        exit 1
    fi

    IFS=$'\t' read -r max_bandwidth peak_delay peak_latency <"$summary_tmp"
    set_summary_value_by_key "$summary_key" "$max_bandwidth"
    echo "$summary_label summary: max_bandwidth=${max_bandwidth}MB/S, delay=${peak_delay}, latency=${peak_latency}ns"
}

parse_mlc_peak_injection_output() {
    local output_file="$1"
    local summary_tmp

    summary_tmp=$(mktemp "$SCRIPT_DIR/mlc_peak_summary.XXXXXX.tmp")
    TMP_FILES+=("$summary_tmp")

    if ! awk '
        /ALL Reads[[:space:]]*:/ {
            print "mlc_all_read_mixed_bw\t" $NF
            found_all = 1
        }
        /3:1 Reads-Writes[[:space:]]*:/ {
            print "mlc_3r1w_mixed_bw\t" $NF
            found_3r1w = 1
        }
        /2:1 Reads-Writes[[:space:]]*:/ {
            print "mlc_2r1w_mixed_bw\t" $NF
            found_2r1w = 1
        }
        /1:1 Reads-Writes[[:space:]]*:/ {
            print "mlc_1r1w_mixed_bw\t" $NF
            found_1r1w = 1
        }
        /Stream-triad like[[:space:]]*:/ {
            print "mlc_stream_triad_bw\t" $NF
            found_stream = 1
        }
        END {
            if (!(found_all && found_3r1w && found_2r1w && found_1r1w && found_stream)) {
                exit 1
            }
        }
    ' "$output_file" >"$summary_tmp"; then
        echo "error: failed to parse mlc --peak_injection_bandwidth output"
        exit 1
    fi

    while IFS=$'\t' read -r metric_key value; do
        if [ -n "$metric_key" ] && [ -n "$value" ]; then
            set_summary_value_by_key "$metric_key" "$value"
        fi
    done <"$summary_tmp"
}

run_mlc_peak_injection_bandwidth_test() {
    local output_file="$RESULT_DIR/raw/mlc_peak_injection_bandwidth.log"

    echo "========================================"
    echo "Running MLC: peak_injection_bandwidth"
    echo "========================================"

    if ! run_logged_command "$output_file" "$MLC_BIN" --peak_injection_bandwidth; then
        echo "error: mlc --peak_injection_bandwidth failed"
        exit 1
    fi

    parse_mlc_peak_injection_output "$output_file"
}

run_mlc_bandwidth_matrix_test() {
    local output_file="$RESULT_DIR/raw/mlc_bandwidth_matrix.log"

    echo "========================================"
    echo "Running MLC: bandwidth_matrix"
    echo "========================================"

    if ! run_logged_command "$output_file" "$MLC_BIN" --bandwidth_matrix; then
        echo "error: mlc --bandwidth_matrix failed"
        exit 1
    fi

    parse_mlc_numa_matrix_output \
        "$output_file" \
        "MLC -- bandwidth_matrix" \
        "MB/S" \
        "mlc_local_read_mixed_bw" \
        "mlc_remote_read_mixed_bw"
}

create_archive() {
    if ! tar -czf "$ARCHIVE_PATH" -C "$SCRIPT_DIR" "$(basename "$RESULT_DIR")"; then
        echo "error: failed to package result archive"
        exit 1
    fi
}

main() {
    resolve_requested_runtime_options "$@"

    require_command awk
    require_command date
    require_command dmidecode
    require_command lscpu
    require_command make
    require_command numactl
    require_command tar
    require_command tee

    ensure_test_binaries
    collect_system_metadata
    detect_numa_layout
    prepare_output_paths
    init_summary_template
    init_csv_outputs
    write_metadata_files
    compile_test_tools_if_needed

    echo "Result directory: $RESULT_DIR"
    echo "Summary CSV: $CSV_OUTPUT_PATH"
    echo "Curve CSV: $LAT_CURVE_CSV_PATH"
    echo "Runtime mode: $RUNTIME_MODE"
    echo "Runtime detail: $RUNTIME_MODE_DESCRIPTION"
    echo "Manual-like flow:"
    echo "  1. make            (optional, add -f to enable)"
    echo "  2. numactl -C $CPU_BIND -m $LOCAL_NODE ./lat_mem_rd ${LAT_MEM_ARGS[*]}"
    if [ -n "$REMOTE_NODE" ] && [ "$REMOTE_NODE" != "$LOCAL_NODE" ]; then
        echo "  3. numactl -C $CPU_BIND -m $REMOTE_NODE ./lat_mem_rd ${LAT_MEM_ARGS[*]}"
    fi
    echo "  4. ./mlc --latency_matrix"
    echo "  5. ./mlc --latency_matrix -l256"
    echo "  6. ./mlc --loaded_latency -d0 -o dram_perthread.txt -t$MLC_SAMPLE_TIME -T"
    echo "  7. ./mlc --peak_injection_bandwidth"
    echo "  8. ./mlc --bandwidth_matrix"
    run_lat_mem_rd_test "local" "$LOCAL_NODE" "lat_mem_rd-local-access"

    if [ -n "$REMOTE_NODE" ] && [ "$REMOTE_NODE" != "$LOCAL_NODE" ]; then
        run_lat_mem_rd_test "remote" "$REMOTE_NODE" "lat_mem_rd-remote-access"
    else
        echo "warning: no remote NUMA node detected, skip remote lat_mem_rd test"
    fi

    run_mlc_latency_matrix_test
    run_mlc_idle_random_latency_test
    run_mlc_loaded_latency_profile_suite
    run_mlc_peak_injection_bandwidth_test
    run_mlc_bandwidth_matrix_test
    write_summary_csv
    create_archive

    echo "All tests completed."
    echo "Summary CSV saved to: $CSV_OUTPUT_PATH"
    echo "Curve CSV saved to: $LAT_CURVE_CSV_PATH"
    echo "MLC matrix CSV saved to: $MLC_MATRIX_CSV_PATH"
    echo "Archive saved to: $ARCHIVE_PATH"
}

main "$@"
