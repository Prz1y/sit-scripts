#!/bin/bash

set -u
set -o pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ORIG_SCRIPT="$SCRIPT_DIR/run.sh"
CORES=(2 4 8 16 32 64)
TMP_FILES=()
FORWARD_ARGS=("$@")
REQUESTED_COMPILER="opencc"
REQUESTED_RUN_TYPE="multi"
EFFECTIVE_ARGS=()
CSV_OUTPUT_PATH=""
NUMACTL_H_OUTPUT=""
RESULT_DIR=""
RAW_OUTPUT_DIR=""

cleanup() {
    local file
    for file in "${TMP_FILES[@]}"; do
        if [ -n "$file" ] && [ -e "$file" ]; then
            rm -f "$file"
        fi
    done
}

trap cleanup EXIT INT TERM

if [ ! -f "$ORIG_SCRIPT" ]; then
    echo "error: run.sh not found in $SCRIPT_DIR"
    exit 1
fi

resolve_requested_runtime_options() {
    local idx arg next_idx

    for ((idx = 0; idx < ${#FORWARD_ARGS[@]}; idx++)); do
        arg="${FORWARD_ARGS[$idx]}"
        case "$arg" in
            -c)
                next_idx=$((idx + 1))
                if [ "$next_idx" -lt "${#FORWARD_ARGS[@]}" ]; then
                    REQUESTED_COMPILER="${FORWARD_ARGS[$next_idx]}"
                fi
                ;;
            -c*)
                if [ "$arg" != "-c" ]; then
                    REQUESTED_COMPILER="${arg#-c}"
                fi
                ;;
            -t)
                next_idx=$((idx + 1))
                if [ "$next_idx" -lt "${#FORWARD_ARGS[@]}" ]; then
                    REQUESTED_RUN_TYPE="${FORWARD_ARGS[$next_idx]}"
                fi
                ;;
            -t*)
                if [ "$arg" != "-t" ]; then
                    REQUESTED_RUN_TYPE="${arg#-t}"
                fi
                ;;
        esac
    done
}

has_gcc() {
    command -v gcc >/dev/null 2>&1
}

collect_numactl_h_output() {
    if command -v numactl >/dev/null 2>&1; then
        NUMACTL_H_OUTPUT=$(numactl -H 2>&1)
    else
        NUMACTL_H_OUTPUT="numactl is not installed"
    fi
}

prepare_runtime_args() {
    EFFECTIVE_ARGS=("${FORWARD_ARGS[@]}")

    case "$REQUESTED_COMPILER" in
        opencc)
            return 0
            ;;
        gcc)
            if ! has_gcc; then
                echo "error: gcc is not installed. Please install gcc and try again."
                exit 1
            fi
            ;;
    esac
}

init_csv_output() {
    local timestamp

    timestamp=$(date +%Y%m%d_%H%M%S)
    RESULT_DIR="$SCRIPT_DIR/stream_results_${REQUESTED_COMPILER}_${REQUESTED_RUN_TYPE}_${timestamp}"
    RAW_OUTPUT_DIR="$RESULT_DIR/raw"
    mkdir -p "$RAW_OUTPUT_DIR"

    CSV_OUTPUT_PATH="$RESULT_DIR/stream_summary_${REQUESTED_COMPILER}_${REQUESTED_RUN_TYPE}_${timestamp}.csv"

    # Keep only the result table header in English.
    printf '"Baseline","Threads","Unit","Value"\n' >"$CSV_OUTPUT_PATH"
}

append_round_summary_to_csv() {
    local core_count="$1"
    local round_output_file="$2"

    # Extract only the four STREAM result rows and write them into the CSV table.
    if ! awk -v core_count="$core_count" '
        BEGIN {
            found = 0
        }
        /^[[:space:]]*(Copy|Scale|Add|Triad):/ {
            op = $1
            sub(/:$/, "", op)
            found = 1
            printf "\"Stream-%s\",\"%s\",\"MB/S\",\"%s\"\n", op, core_count, $2
        }
        END {
            if (!found) {
                exit 1
            }
        }
    ' "$round_output_file" >>"$CSV_OUTPUT_PATH"; then
        echo "error: failed to extract STREAM summary rows for ${core_count} cores"
        exit 1
    fi
}

append_numactl_h_to_csv() {
    local line

    printf '"","","",""\n' >>"$CSV_OUTPUT_PATH"
    printf '"===== numactl -H =====","","",""\n' >>"$CSV_OUTPUT_PATH"

    while IFS= read -r line; do
        line=${line//\"/\"\"}
        printf '"numactl -H","","","%s"\n' "$line" >>"$CSV_OUTPUT_PATH"
    done <<<"$NUMACTL_H_OUTPUT"
}

create_temp_script() {
    local core_count="$1"
    local tmp_script

    tmp_script=$(mktemp "$SCRIPT_DIR/run_tests.${core_count}.XXXXXX.sh") || return 1
    TMP_FILES+=("$tmp_script")

    awk -v target_cores="$core_count" '
    {
        if ($0 ~ /^omp_threads=\$\(echo \$memory_cpulist \| xargs \| wc -w\)$/) {
            print "omp_threads=$(count_word_list $memory_cpulist)"
            print "if [ \"$run_type\" = \"$RUN_TYPE_MULTI\" ] && [ \"$target_cores\" -gt 0 ]; then"
            print "    full_omp_threads=$omp_threads"
            print "    full_memory_cpulist=$(normalize_word_list $memory_cpulist)"
            print "    memory_cpulist=$(take_first_n_words \"$target_cores\" $memory_cpulist)"
            print "    cpulist=$memory_cpulist"
            print "    omp_threads=$(count_word_list $memory_cpulist)"
            print "    if [ \"$omp_threads\" -eq 0 ]; then"
            print "        echo \"error: no CPU cores selected for target_cores=$target_cores\""
            print "        exit 1"
            print "    fi"
            print "fi"
            next
        }

        print $0

        if ($0 == "opencc_env_status=0") {
            print "target_cores=" target_cores
            print "full_omp_threads=0"
            print "full_memory_cpulist=\"\""
            print "scaled_array_size=0"
            print ""
            print "has_opencc_compiler() {"
            print "    command -v opencc >/dev/null 2>&1"
            print "}"
            print ""
            print "normalize_word_list() {"
            print "    printf \"%s\\n\" \"$*\""
            print "}"
            print ""
            print "count_word_list() {"
            print "    echo $#"
            print "}"
            print ""
            print "take_first_n_words() {"
            print "    local limit=\"$1\""
            print "    local word"
            print "    local -a selected_words=()"
            print ""
            print "    shift"
            print "    for word in \"$@\"; do"
            print "        selected_words+=(\"$word\")"
            print "        if [ \"${#selected_words[@]}\" -ge \"$limit\" ]; then"
            print "            break"
            print "        fi"
            print "    done"
            print ""
            print "    printf \"%s\\n\" \"${selected_words[*]}\""
            print "}"
            print ""
            print "fallback_to_gcc_for_target() {"
            print "    local target_array_size=\"$1\""
            print ""
            print "    if ! command -v gcc >/dev/null 2>&1; then"
            print "        echo \"error: target opencc binary is missing, opencc compiler is unavailable, and gcc is not installed\""
            print "        exit 1"
            print "    fi"
            print ""
            print "    echo \"warning: target opencc binary is missing and opencc compiler is unavailable. Fallback to gcc for target_cores=$target_cores.\""
            print "    compiler_type=\"$COMPILER_TYPE_GCC\""
            print "    hugepage_status=$HUGEPAGE_STATUS_ALWAYS"
            print "    gcc $HYGON_GCC_MUTLI_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$target_array_size -DNTIMES=$dntimes ./$compiler_type/stream.c -o ./$compiler_type/${compiler_type}-multi"
            print "    run_path=\"$cur_path/$compiler_type/${compiler_type}-$RUN_TYPE_MULTI\""
            print "}"
            print ""
            print "compile_opencc_multi_binary() {"
            print "    local target_array_size=\"$1\""
            print "    local target_opencc_path=\"$cur_path/$COMPILER_TYPE_OPENCC/${COMPILER_TYPE_OPENCC}-$RUN_TYPE_MULTI-$target_array_size\""
            print ""
            print "    opencc $HYGON_OPENCC_MUTLI_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$target_array_size -DNTIMES=$dntimes ./$COMPILER_TYPE_OPENCC/stream.c -o \"$target_opencc_path\""
            print "    run_path=\"$target_opencc_path\""
            print "}"
            print ""
            print "ensure_opencc_multi_binary() {"
            print "    local target_array_size=\"$1\""
            print "    local target_opencc_path=\"$cur_path/$COMPILER_TYPE_OPENCC/${COMPILER_TYPE_OPENCC}-$RUN_TYPE_MULTI-$target_array_size\""
            print ""
            print "    if [ -e \"$target_opencc_path\" ]; then"
            print "        run_path=\"$target_opencc_path\""
            print "        echo \"Reusing existing opencc binary: $target_opencc_path\""
            print "        return 0"
            print "    fi"
            print ""
            print "    if has_opencc_compiler; then"
            print "        if ! compile_opencc_multi_binary \"$target_array_size\"; then"
            print "            echo \"error: failed to compile target opencc binary: $target_opencc_path\""
            print "            exit 1"
            print "        fi"
            print "        return 0"
            print "    fi"
            print ""
            print "    fallback_to_gcc_for_target \"$target_array_size\""
            print "}"
            print ""
            print "# 将 /sys 中的缓存容量统一转换为 KiB，便于后续按拓扑比例缩放 array_size。"
            print "read_cache_size_kib() {"
            print "    local raw_size=\"$1\""
            print "    local size_value size_unit"
            print ""
            print "    size_value=${raw_size%%[!0-9]*}"
            print "    size_unit=${raw_size#$size_value}"
            print ""
            print "    case \"$size_unit\" in"
            print "        K|k|\"\")"
            print "            echo \"$size_value\""
            print "            ;;"
            print "        M|m)"
            print "            echo $((size_value * 1024))"
            print "            ;;"
            print "        G|g)"
            print "            echo $((size_value * 1024 * 1024))"
            print "            ;;"
            print "        *)"
            print "            echo 0"
            print "            ;;"
            print "    esac"
            print "}"
        }

        if ($0 == "# 设置内存大页状态") {
            print "if [ \"$run_type\" = \"$RUN_TYPE_MULTI\" ] && [ \"$target_cores\" -gt 0 ] && [ \"$full_omp_threads\" -gt 0 ] && [ \"$omp_threads\" -gt 0 ]; then"
            print "    if [ \"$omp_threads\" -lt \"$full_omp_threads\" ]; then"
            print "        # run.sh 的默认 array_size 基于整机可访问 L3 容量估算。"
            print "        # 这里不再只按线程数线性缩放，而是按选中 CPU 覆盖到的 L3 拓扑比例缩放："
            print "        # - 跨多个 L3 域时，按域容量累计；"
            print "        # - 同一 L3 域只选中部分线程时，按该域线程覆盖比例折算；"
            print "        # - 若系统无法提供 L3 拓扑信息，则回退到原来的线程比例缩放。"
            print "        selected_effective_l3_kib=0"
            print "        full_l3_total_kib=0"
            print "        scale_mode=\"thread-ratio-fallback\""
            print "        declare -A full_l3_threads=()"
            print "        declare -A selected_l3_threads=()"
            print "        declare -A l3_cache_kib=()"
            print ""
            print "        for cpu_id in $full_memory_cpulist; do"
            print "            cache_id_path=\"/sys/devices/system/cpu/cpu${cpu_id}/cache/index3/id\""
            print "            cache_size_path=\"/sys/devices/system/cpu/cpu${cpu_id}/cache/index3/size\""
            print "            if [ ! -r \"$cache_id_path\" ] || [ ! -r \"$cache_size_path\" ]; then"
            print "                continue"
            print "            fi"
            print ""
            print "            l3_key=$(cat \"$cache_id_path\" 2>/dev/null)"
            print "            if [ -z \"$l3_key\" ]; then"
            print "                l3_key=\"cpu${cpu_id}\""
            print "            fi"
            print ""
            print "            full_l3_threads[$l3_key]=$(( ${full_l3_threads[$l3_key]:-0} + 1 ))"
            print "            if [ -z \"${l3_cache_kib[$l3_key]+x}\" ]; then"
            print "                cache_size_raw=$(cat \"$cache_size_path\" 2>/dev/null)"
            print "                l3_cache_kib[$l3_key]=$(read_cache_size_kib \"$cache_size_raw\")"
            print "            fi"
            print "        done"
            print ""
            print "        for cpu_id in $memory_cpulist; do"
            print "            cache_id_path=\"/sys/devices/system/cpu/cpu${cpu_id}/cache/index3/id\""
            print "            if [ ! -r \"$cache_id_path\" ]; then"
            print "                continue"
            print "            fi"
            print ""
            print "            l3_key=$(cat \"$cache_id_path\" 2>/dev/null)"
            print "            if [ -z \"$l3_key\" ]; then"
            print "                l3_key=\"cpu${cpu_id}\""
            print "            fi"
            print ""
            print "            selected_l3_threads[$l3_key]=$(( ${selected_l3_threads[$l3_key]:-0} + 1 ))"
            print "        done"
            print ""
            print "        for l3_key in \"${!full_l3_threads[@]}\"; do"
            print "            domain_cache_kib=${l3_cache_kib[$l3_key]:-0}"
            print "            domain_full_threads=${full_l3_threads[$l3_key]:-0}"
            print "            domain_selected_threads=${selected_l3_threads[$l3_key]:-0}"
            print ""
            print "            if [ \"$domain_cache_kib\" -le 0 ] || [ \"$domain_full_threads\" -le 0 ]; then"
            print "                continue"
            print "            fi"
            print ""
            print "            full_l3_total_kib=$((full_l3_total_kib + domain_cache_kib))"
            print "            if [ \"$domain_selected_threads\" -gt 0 ]; then"
            print "                selected_effective_l3_kib=$((selected_effective_l3_kib + (domain_cache_kib * domain_selected_threads + domain_full_threads - 1) / domain_full_threads))"
            print "            fi"
            print "        done"
            print ""
            print "        if [ \"$selected_effective_l3_kib\" -gt 0 ] && [ \"$full_l3_total_kib\" -gt 0 ]; then"
            print "            scale_mode=\"l3-topology\""
            print "            scaled_array_size=$(((array_size * selected_effective_l3_kib + full_l3_total_kib - 1) / full_l3_total_kib))"
            print "        else"
            print "            scaled_array_size=$(((array_size * omp_threads + full_omp_threads - 1) / full_omp_threads))"
            print "            selected_effective_l3_kib=$omp_threads"
            print "            full_l3_total_kib=$full_omp_threads"
            print "        fi"
            print "        if [ \"$scaled_array_size\" -lt 1 ]; then"
            print "            scaled_array_size=1"
            print "        fi"
            print "        array_size=$scaled_array_size"
            print "        echo \"Adjusted STREAM_ARRAY_SIZE=$array_size using $scale_mode scale ($omp_threads/$full_omp_threads threads, effective_cache=$selected_effective_l3_kib/$full_l3_total_kib)\""
            print ""
            print "        if [ \"$compiler_type\" = \"$COMPILER_TYPE_OPENCC\" ]; then"
            print "            hugepage_status=$HUGEPAGE_STATUS_NEVER"
            print "            ensure_opencc_multi_binary \"$array_size\""
            print "        elif [ \"$compiler_type\" = \"$COMPILER_TYPE_GCC\" ]; then"
            print "            hugepage_status=$HUGEPAGE_STATUS_ALWAYS"
            print "            gcc $HYGON_GCC_MUTLI_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$array_size -DNTIMES=$dntimes ./$compiler_type/stream.c -o ./$compiler_type/${compiler_type}-multi"
            print "            run_path=\"$cur_path/$compiler_type/${compiler_type}-${run_type}\""
            print "        fi"
            print "    fi"
            print "fi"
        }

        if ($0 == "# 根据model判断启动的测试线程数和绑核方") {
            print "if [ \"$compiler_type\" = \"$COMPILER_TYPE_OPENCC\" ] && [ \"$run_type\" = \"$RUN_TYPE_MULTI\" ]; then"
            print "    hugepage_status=$HUGEPAGE_STATUS_NEVER"
            print "    ensure_opencc_multi_binary \"$array_size\""
            print "fi"
            print ""
        }
    }
    ' "$ORIG_SCRIPT" >"$tmp_script"

    chmod +x "$tmp_script"
    printf '%s\n' "$tmp_script"
}  

resolve_requested_runtime_options
prepare_runtime_args
collect_numactl_h_output
init_csv_output

echo "Starting Stream tests for different core counts..."
echo "Result directory: $RESULT_DIR"
echo "CSV summary will be written to: $CSV_OUTPUT_PATH"

for c in "${CORES[@]}"; do
    round_output_file="$RAW_OUTPUT_DIR/stream_${c}_cores.log"
    if ! : >"$round_output_file"; then
        echo "error: failed to create output capture file for ${c} cores"
        exit 1
    fi

    echo "========================================"
    echo "Testing with ${c} cores"
    echo "========================================"

    tmp_script=$(create_temp_script "$c") || {
        echo "error: failed to create temporary script for ${c} cores"
        exit 1
    }

    if ! (
        cd "$SCRIPT_DIR" &&
        "$tmp_script" "${EFFECTIVE_ARGS[@]}"
    ) 2>&1 | tee "$round_output_file"; then
        echo "error: Stream test failed for ${c} cores"
        exit 1
    fi

    append_round_summary_to_csv "$c" "$round_output_file"

    rm -f "$tmp_script"
    echo
    echo
done

append_numactl_h_to_csv

echo "All tests completed."
echo "Result directory saved to: $RESULT_DIR"
echo "CSV summary saved to: $CSV_OUTPUT_PATH"
