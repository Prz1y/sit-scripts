#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import re
import sys
from pathlib import Path
import pandas as pd


def extract_from_fio(filename_str, content):
    """
    从 fio 日志内容中提取性能数据
    """
    name = filename_str.lower()

    # === 提取 Block Size: 4k ===
    bs_match = re.search(r'(\d+)[kK]', filename_str)
    block_size = f"{bs_match.group(1)}k" if bs_match else "Unknown"

    # === 提取 IO Type 和 WR/RD ===
    io_type = "Unknown"
    wr_rd = None

    if 'rand' in name or 'random' in name:
        if 'mix' in name:
            io_type = "Random_mix"
        else:
            io_type = "Random"
            if 'rd' in name or 'read' in name:
                wr_rd = "RD"
            elif 'wr' in name or 'write' in name:
                wr_rd = "WR"
    elif 'seq' in name or 'sequential' in name:
        if 'mix' in name:
            io_type = "Sequential_mix"
        else:
            io_type = "Sequential"
            if 'rd' in name or 'read' in name:
                wr_rd = "RD"
            elif 'wr' in name or 'write' in name:
                wr_rd = "WR"

    # === Jobs 和 QD ===
    jobs_match = re.search(r'(\d+)job', filename_str)
    qd_match = re.search(r'(?:qd|QD)(\d+)|(\d+)QD', filename_str, re.IGNORECASE)
    jobs = f"{jobs_match.group(1)}job" if jobs_match else "1job"
    queue_depth = f"QD{qd_match.group(1) or qd_match.group(2)}" if qd_match else "QD1"

    result = {
        "Block Size": block_size,
        "IO Type": io_type,
        "Jobs": jobs,
        "Queue Depth": queue_depth,
    }

    # 非混合类新增 WR/RD 字段
    if "mix" not in io_type.lower():
        result["WR/RD"] = wr_rd or "UNK"

    # Mix Ratio（仅混合类）
    mix_ratio = re.search(r'mix[^\d]*(\d{2})', content, re.IGNORECASE)
    if mix_ratio:
        result["Mix Ratio"] = f"{mix_ratio.group(1)}% Read"

    # === 提取 read/write 分支数据 ===
    for op in ['read', 'write']:
        # 查找分支起始
        start = re.search(rf'^\s*{op}:', content, re.MULTILINE | re.IGNORECASE)
        if not start:
            continue

        # 截取到下一个 read/write/cpu/Run status
        next_match = re.search(
            r'\n\s*(?:read|write|cpu|Run status)',
            content[start.end():],
            re.IGNORECASE
        )
        end = len(content) if not next_match else start.end() + next_match.start()
        section = content[start.start():end]

        prefix = "Read" if op == "read" else "Write"

        # ---  带宽：支持 MiB/s 和 GiB/s，统一转换为 MiB/s ---
        bw_match = re.search(r'BW=(\d+(?:\.\d+)?)(MiB/s|GiB/s)', section, re.IGNORECASE)
        if bw_match:
            bw_value = float(bw_match.group(1))
            bw_unit = bw_match.group(2).lower()
            # 如果是 GiB/s，转换为 MiB/s (1 GiB = 1024 MiB)
            if bw_unit == 'gib/s':
                bw_value *= 1024
            result[f'{prefix} BW (MiB/s)'] = round(bw_value, 2)
        else:
            result[f'{prefix} BW (MiB/s)'] = None

        # --- IOPS ---
        iops_match = re.search(r'IOPS=([\dk.]+)', section, re.IGNORECASE)
        if iops_match:
            val = iops_match.group(1).strip()
            if 'k' in val:
                result[f'{prefix} IOPS'] = int(float(val.replace('k', '')) * 1000)
            else:
                result[f'{prefix} IOPS'] = int(float(val))
        else:
            result[f'{prefix} IOPS'] = None

        # ---  延迟：优先取 clat avg（行业标准）---
        # 先匹配 clat 行，提取单位和 avg 值
        clat_line_match = re.search(r'\bclat\s*\((\w+)\):.*?avg\s*=\s*([0-9.]+)', section, re.IGNORECASE | re.DOTALL)
        
        # 存储当前 section 的延迟单位倍率，供 clat avg 使用
        avg_latency_multiplier = 1.0
        
        if clat_line_match:
            unit = clat_line_match.group(1).lower()  # nsec/usec/msec/sec
            value = float(clat_line_match.group(2))
            
            # 统一换算为 usec (微秒)
            if unit == 'nsec':
                latency_us = value / 1000.0
                avg_latency_multiplier = 1.0 / 1000.0
            elif unit == 'usec':
                latency_us = value  # 无需转换
                avg_latency_multiplier = 1.0
            elif unit == 'msec':
                latency_us = value * 1000.0  # msec -> usec
                avg_latency_multiplier = 1000.0
            elif unit == 'sec':
                latency_us = value * 1000000.0  # sec -> usec
                avg_latency_multiplier = 1000000.0
            else:
                latency_us = value  # 未知单位，假设是 usec
                avg_latency_multiplier = 1.0
            
            result[f'{prefix} Lat (us)'] = round(latency_us, 2)
        else:
            # 回退到 lat
            lat_match = re.search(r'\blat\b.*?avg\s*=\s*([0-9.]+)', section, re.IGNORECASE | re.DOTALL)
            result[f'{prefix} Lat (us)'] = round(float(lat_match.group(1)), 2) if lat_match else None

        # --- 【已修复】QoS 百分位：独立解析单位 ---
        # 先查找 clat percentiles 行的单位声明
        percentiles_unit_match = re.search(r'clat percentiles\s*\((\w+)\):', section, re.IGNORECASE)
        qos_unit = 'usec'  # 默认单位
        qos_multiplier = 1.0
        
        if percentiles_unit_match:
            unit = percentiles_unit_match.group(1).lower()
            if unit == 'nsec':
                qos_multiplier = 1.0 / 1000.0
            elif unit == 'usec':
                qos_multiplier = 1.0
            elif unit == 'msec':
                qos_multiplier = 1000.0
            elif unit == 'sec':
                qos_multiplier = 1000000.0
            else:
                qos_multiplier = 1.0

        def find_qos(pct_key):
            # 在 percentiles 块内查找对应百分位
            pattern = rf'clat percentiles.*?(?:\|\s*)?{pct_key}\s*=\s*\[\s*(\d+)\]'
            match = re.search(pattern, section, re.IGNORECASE | re.DOTALL)
            if match:
                raw_value = int(match.group(1))
                # 使用百分位自己的单位倍率转换
                return int(round(raw_value * qos_multiplier))
            return None

        result[f'{prefix} QoS 99% (us)'] = find_qos(r'99\.0*th')
        result[f'{prefix} QoS 99.9% (us)'] = find_qos(r'99\.90*th')
        result[f'{prefix} QoS 99.99% (us)'] = find_qos(r'99\.990*th')

    return result


def classify_to_six_category(filename_str):
    """分类到 6 个 sheet"""
    name = str(filename_str).lower()
    if 'rand' in name and 'mix' in name:
        return "随机混合读写"
    elif 'seq' in name and 'mix' in name:
        return "顺序混合读写"
    elif 'rand' in name and ('rd' in name or 'read' in name):
        return "随机读"
    elif 'rand' in name and ('wr' in name or 'write' in name):
        return "随机写"
    elif 'seq' in name and ('rd' in name or 'read' in name):
        return "顺序读"
    elif 'seq' in name and ('wr' in name or 'write' in name):
        return "顺序写"
    else:
        return None


def main():
    LOG_DIR = "."  # 当前目录
    OUTPUT_FILE = "Spdk_Single_Disk_Performance_Report.xlsx"

    log_dir = Path(LOG_DIR)
    if not log_dir.exists():
        print(f"目录不存在：{LOG_DIR}")
        return

    log_files = list(log_dir.glob("*.log")) + list(log_dir.glob("*.txt"))
    if not log_files:
        print("未找到任何 .log 或 .txt 文件")
        return

    print(f"🔍 发现 {len(log_files)} 个测试日志文件...")

    # 初始化六个 sheet 的容器
    results = {
        "随机读": [],
        "随机写": [],
        "顺序读": [],
        "顺序写": [],
        "随机混合读写": [],
        "顺序混合读写": []
    }

    for f in log_files:
        try:
            with open(f, 'r', encoding='utf-8', errors='ignore') as fp:
                content = fp.read()

            data = extract_from_fio(f.name, content)
            data["Test Name"] = f.stem
            data["File"] = f.name

            sheet_name = classify_to_six_category(f.name)
            if sheet_name is None:
                print(f"跳过无法识别：{f.name}")
                continue

            results[sheet_name].append(data)

        except Exception as e:
            print(f"解析失败：{f.name} -> {e}")

    # 写入 Excel
    with pd.ExcelWriter(OUTPUT_FILE, engine='openpyxl') as writer:
        for sheet_name, data_list in results.items():
            if not data_list:
                continue

            df = pd.DataFrame(data_list)

            if "混合" in sheet_name:
                cols = [
                    "Test Name", "Block Size", "IO Type", "Jobs", "Queue Depth", "Mix Ratio",
                    "Read IOPS", "Read BW (MiB/s)", "Read Lat (us)", "Read QoS 99% (us)", "Read QoS 99.9% (us)", "Read QoS 99.99% (us)",
                    "Write IOPS", "Write BW (MiB/s)", "Write Lat (us)", "Write QoS 99% (us)", "Write QoS 99.9% (us)", "Write QoS 99.99% (us)"
                ]
            else:
                op = "Read" if "读" in sheet_name else "Write"
                cols = [
                    "Test Name", "Block Size", "IO Type", "WR/RD", "Jobs", "Queue Depth",
                    f"{op} IOPS", f"{op} BW (MiB/s)", f"{op} Lat (us)",
                    f"{op} QoS 99% (us)", f"{op} QoS 99.9% (us)", f"{op} QoS 99.99% (us)"
                ]

            available_cols = [c for c in cols if c in df.columns]
            df = df.reindex(columns=available_cols, fill_value=None)
            df.to_excel(writer, sheet_name=sheet_name, index=False)

    print(f"\n 成功生成报告：{OUTPUT_FILE}")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n用户中断")
    except Exception as e:
        print(f"\n错误：{e}")
