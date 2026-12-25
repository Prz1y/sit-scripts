#!/bin/bash
# =============================================================================
# 工具函数脚本 (被其它脚本 source 引用, 也可独立执行做转换)
# -----------------------------------------------------------------------------
# 独立用法:
#   ./utils.sh 0,2        → 0x05
#   ./utils.sh 0-3        → 0x0f
#   ./utils.sh 0,2-3,7    → 0x8d
# source 用法:
#   source ./utils.sh
#   mask=$(cpu_ids_to_mask "0,2")   # → 0x05
# =============================================================================

# -----------------------------------------------------------------------------
# cpu_ids_to_mask: 解析 CPU id 描述, 输出十六进制亲和性掩码 (形如 0x05)
# -----------------------------------------------------------------------------
# 入参: CPU id 描述字符串, 支持以下 (可混合, 逗号分隔):
#   单个:  "3"        → 0x08   (bit3)
#   列表:  "0,2"      → 0x05   (bit0|bit2)
#   区间:  "0-3"      → 0x0f   (bit0..bit3)
#   混合:  "0,2-3,7"  → 0x8d
# 出参: 标准输出打印掩码 (至少 2 位十六进制, 前缀 0x); 非法输入打印到 stderr 并返回 1
# 注意: 依赖 bash 64 位整型, 仅支持 CPU id 0-62 (bit63 会溢出为负)
# -----------------------------------------------------------------------------
cpu_ids_to_mask() {
    local spec="$1"
    if [ -z "${spec}" ]; then
        echo "cpu_ids_to_mask: 缺少 CPU id 参数" >&2
        return 1
    fi

    local mask=0
    local part
    local IFS=','
    for part in ${spec}; do
        part="${part//[[:space:]]/}"        # 去空白
        [ -z "${part}" ] && continue
        if [[ "${part}" == *-* ]]; then
            # 区间 a-b
            local start="${part%%-*}"
            local end="${part##*-}"
            if ! [[ "${start}" =~ ^[0-9]+$ && "${end}" =~ ^[0-9]+$ ]]; then
                echo "cpu_ids_to_mask: 非法区间 '${part}'" >&2
                return 1
            fi
            if [ "${start}" -gt "${end}" ]; then
                echo "cpu_ids_to_mask: 区间起点大于终点 '${part}'" >&2
                return 1
            fi
            if [ "${end}" -gt 62 ]; then
                echo "cpu_ids_to_mask: CPU id ${end} 超出支持范围 (0-62)" >&2
                return 1
            fi
            local c
            for ((c = start; c <= end; c++)); do
                mask=$(( mask | (1 << c) ))
            done
        else
            # 单个 id
            if ! [[ "${part}" =~ ^[0-9]+$ ]]; then
                echo "cpu_ids_to_mask: 非法 CPU id '${part}'" >&2
                return 1
            fi
            if [ "${part}" -gt 62 ]; then
                echo "cpu_ids_to_mask: CPU id ${part} 超出支持范围 (0-62)" >&2
                return 1
            fi
            mask=$(( mask | (1 << part) ))
        fi
    done

    # 输出至少 2 位十六进制, 形如 0x05 / 0x0f / 0x8d
    printf "0x%02x\n" "${mask}"
}

# -----------------------------------------------------------------------------
# cpu_range_to_mask: 从起始核 + 连续核数生成掩码 (供多盘绑核内部使用)
#   cpu_range_to_mask <start_core> <count>
#   cpu_range_to_mask 0 1  → 0x01
#   cpu_range_to_mask 2 2  → 0x0c
# -----------------------------------------------------------------------------
cpu_range_to_mask() {
    local start="$1"
    local count="$2"
    if ! [[ "${start}" =~ ^[0-9]+$ && "${count}" =~ ^[0-9]+$ ]] || [ "${count}" -lt 1 ]; then
        echo "cpu_range_to_mask: 参数非法 (start='${start}' count='${count}')" >&2
        return 1
    fi
    cpu_ids_to_mask "${start}-$((start + count - 1))"
}

# -----------------------------------------------------------------------------
# 独立执行入口: 未被 source 时, 把命令行参数当作 CPU id 描述转换
# -----------------------------------------------------------------------------
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    if [ "$#" -lt 1 ]; then
        echo "用法: $0 <cpu_id_spec>    例如: $0 0,2-3  → 0x0d" >&2
        exit 1
    fi
    cpu_ids_to_mask "$1"
fi
