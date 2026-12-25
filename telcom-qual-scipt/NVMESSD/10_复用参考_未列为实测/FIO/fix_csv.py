#!/usr/bin/env python3
"""
Fix broken CSV files for 3.2T FIO test results.

Root cause: Parallel test execution caused each pattern to appear twice
in the log. The bash filter script's grep captured multi-line values
when patterns matched multiple blocks, which broke CSV line structure.

This script extracts only the LAST occurrence of each pattern (which
contains the actual test results), producing clean single-line-per-device CSV.
"""
import re
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
os.chdir(SCRIPT_DIR)

DEVICES = ['nvme0n1', 'nvme1n1', 'nvme2n1', 'nvme3n1']

SEQ_PATTERNS = [
    '128k_1_32', '128k_1_64', '128k_1_128', '128k_1_256', '128k_1_512',
    '4k_2_32', '64k_2_32', '256k_2_32', '1m_2_32'
]

RAND_PATTERNS = [
    '4k_1_1', '4k_1_32', '4k_2_32', '4k_2_256', '4k_4_32', '4k_4_64',
    '4k_8_1', '4k_8_32', '4k_8_64', '4k_8_256', '4k_16_64',
    '8k_1_32', '8k_4_64', '8k_8_1', '8k_8_32', '8k_8_64',
    '64k_2_32', '128k_2_64', '256k_2_32', '1m_2_32'
]

# Regression regex matching bash: [0-9]+\.?[0-9]*[G|g|M|m|K|k]?B/s
BW_RE = re.compile(r'[\d.]+[GMK]?B/s')


def read_log(dev, rw_type):
    """Read a fio log file, return content or None."""
    path = os.path.join(SCRIPT_DIR, f'ssd_{dev}_{rw_type}.log')
    try:
        with open(path, 'r', encoding='utf-8', errors='replace') as f:
            return f.read()
    except FileNotFoundError:
        print(f'WARNING: {path} not found, skipping device {dev}')
        return None


def extract_block_data(content, rw_type, pattern):
    """
    Extract (iops, bandwidth, latency) from the LAST result block
    matching the given pattern. Returns (None, None, None) on failure.

    Replicates the bash logic:
      grep -A4 "read_128k_1_32: (groupid="
      -> grep IOPS for iops/bandwidth
      -> grep -w lat for latency
    """
    # Match: "read_128k_1_32: (groupid=..." or "nvme0n1_randread_4k_1_1: (groupid=..."
    # Random tests may have device name prefix, so don't anchor to line start.
    marker = f'{rw_type}_{pattern}:'
    escaped = re.escape(marker)
    header_re = re.compile(rf'{escaped}\s+\(groupid=')

    matches = list(header_re.finditer(content))
    if not matches:
        return None, None, None

    # Use the LAST occurrence
    last = matches[-1]
    remaining = content[last.start():]
    lines_raw = remaining.split('\n')

    # Collect lines until we have both IOPS and lat info
    block_lines = []
    has_iops = False
    has_lat = False
    for line in lines_raw[:30]:
        block_lines.append(line)
        if 'IOPS=' in line:
            has_iops = True
        if re.search(r'\blat\b', line):
            has_lat = True
        if has_iops and has_lat:
            break

    # --- Extract IOPS ---
    # Bash: grep IOPS | tr -d ' ' | awk -F"," '{print $1}' | awk -F"=" '{print $2}'
    iops_line = ''
    for line in block_lines:
        if 'IOPS=' in line:
            iops_line = line
            break

    if not iops_line:
        return None, None, None

    iops_clean = iops_line.replace(' ', '')
    iops_field = iops_clean.split(',')[0]
    iops = iops_field.split('=')[1] if '=' in iops_field else iops_field

    # --- Extract bandwidth ---
    # Bash: grep IOPS | grep -Eo "[0-9]+\.?[0-9]*[G|g|M|m|K|k]?B/s"
    bw_matches = BW_RE.findall(iops_line)
    # Use the LAST match (the one in parentheses, e.g. "(9205MB/s)")
    bandwidth = bw_matches[-1] if bw_matches else ''

    # --- Extract latency ---
    # Bash: grep -w lat | tr -d ' ' | awk -F"," '{print $(NF-1)}' | awk -F"=" '{print $2}'
    #        grep -w lat | tr -d ' ' | awk -F"," '{print $1}' | grep -Eo "[u|m|n]?sec"
    lat_value = ''
    lat_unit = ''
    for line in block_lines:
        if re.search(r'\blat\b', line) and 'avg=' in line:
            lat_clean = line.replace(' ', '')
            lat_fields = lat_clean.split(',')
            # $(NF-1) for avg value
            avg_kv = lat_fields[-2] if len(lat_fields) >= 2 else ''
            lat_value = avg_kv.split('=')[1] if '=' in avg_kv else ''
            # $1 for unit
            first_field = lat_fields[0]
            unit_match = re.search(r'(?:u|m|n)?sec', first_field)
            lat_unit = unit_match.group(0) if unit_match else ''
            break

    latency = f'{lat_value}{lat_unit}' if lat_value and lat_unit else ''

    return iops, bandwidth, latency


def generate_seq_csv(rw_type):
    """Generate filter_multi_nvme_{rw_type}.csv for seq read/write."""
    out_path = f'filter_multi_nvme_{rw_type}.csv'
    lines = []

    # Header block
    lines.append(f'{rw_type}_test_data')
    lines.append('Model|FW,128k_1_32,,,128k_1_64,,,128k_1_128,,,128k_1_256,,,'
                  '128k_1_512,,,4k_2_32,,,64k_2_32,,,256k_2_32,,,1m_2_32,,,')
    lines.append(',' + 'iops,bandwidth,latency,' * 9)

    dev_data = {}
    for dev in DEVICES:
        content = read_log(dev, rw_type)
        if content is None:
            continue
        row_data = []
        for pattern in SEQ_PATTERNS:
            iops, bw, lat = extract_block_data(content, rw_type, pattern)
            if iops is None:
                print(f'  WARNING: {dev} {rw_type} pattern {pattern} not found')
                iops, bw, lat = '', '', ''
            row_data.append(f'{iops},{bw},{lat}')
        dev_data[dev] = row_data
        lines.append(f'ssd_{dev},' + ','.join(row_data) + ',')
    lines.append('')

    with open(out_path, 'w', encoding='utf-8', newline='') as f:
        f.write('\n'.join(lines) + '\n')

    print(f'Generated {out_path}')


def generate_rand_csv(rw_type):
    """Generate filter_multi_nvme_{rw_type}.csv for random read/write."""
    out_path = f'filter_multi_nvme_{rw_type}.csv'
    lines = []

    # Header block
    lines.append(f'{rw_type}_test_data')
    lines.append('Model|FW,4k_1_1,,,4k_1_32,,,4k_2_32,,,4k_2_256,,,4k_4_32,,,'
                  '4k_4_64,,,4k_8_1,,,4k_8_32,,,4k_8_64,,,4k_8_256,,,4k_16_64,,,'
                  '8k_1_32,,,8k_4_64,,,8k_8_1,,,8k_8_32,,,8k_8_64,,,'
                  '64k_2_32,,,128k_2_64,,,256k_2_32,,,1m_2_32,,,')
    lines.append(',' + 'iops,bandwidth,latency,' * 20)

    dev_data = {}
    for dev in DEVICES:
        content = read_log(dev, rw_type)
        if content is None:
            continue
        row_data = []
        for pattern in RAND_PATTERNS:
            iops, bw, lat = extract_block_data(content, rw_type, pattern)
            if iops is None:
                print(f'  WARNING: {dev} {rw_type} pattern {pattern} not found')
                iops, bw, lat = '', '', ''
            row_data.append(f'{iops},{bw},{lat}')
        dev_data[dev] = row_data
        lines.append(f'ssd_{dev},' + ','.join(row_data) + ',')
    lines.append('')

    with open(out_path, 'w', encoding='utf-8', newline='') as f:
        f.write('\n'.join(lines) + '\n')

    print(f'Generated {out_path}')


def main():
    print(f'Working dir: {SCRIPT_DIR}')

    # Backup old CSVs
    backup_dir = os.path.join(SCRIPT_DIR, 'csv_backup')
    os.makedirs(backup_dir, exist_ok=True)

    for csv_file in ['filter_multi_nvme_read.csv', 'filter_multi_nvme_write.csv',
                     'filter_multi_nvme_randread.csv', 'filter_multi_nvme_randwrite.csv',
                     'filter_multi_nvme_Result.csv']:
        src = os.path.join(SCRIPT_DIR, csv_file)
        if os.path.exists(src):
            dst = os.path.join(backup_dir, csv_file)
            with open(src, 'rb') as fsrc:
                with open(dst, 'wb') as fdst:
                    fdst.write(fsrc.read())
            print(f'Backed up {csv_file} -> csv_backup/')

    # Generate individual CSVs
    print('\n--- Generating sequence CSVs ---')
    generate_seq_csv('read')
    generate_seq_csv('write')

    print('\n--- Generating random CSVs ---')
    generate_rand_csv('randread')
    generate_rand_csv('randwrite')

    # Concatenate into Result.csv
    print('\n--- Concatenating Result.csv ---')
    result_parts = [
        'filter_multi_nvme_read.csv',
        'filter_multi_nvme_write.csv',
        'filter_multi_nvme_randread.csv',
        'filter_multi_nvme_randwrite.csv'
    ]
    with open('filter_multi_nvme_Result.csv', 'w', encoding='utf-8', newline='') as out:
        for part in result_parts:
            with open(part, 'r', encoding='utf-8') as fin:
                out.write(fin.read())

    print('Generated filter_multi_nvme_Result.csv')
    print('\nDone. Old CSVs backed up to csv_backup/')


if __name__ == '__main__':
    main()
