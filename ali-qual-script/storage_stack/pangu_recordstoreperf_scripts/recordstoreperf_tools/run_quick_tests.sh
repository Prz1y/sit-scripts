#!/bin/bash
# =============================================================================
# recordstoreperf 快速验证一键脚本（薄封装）
# -----------------------------------------------------------------------------
# 每个 case 仅运行 1 种参数组合、runtime=10s，用于快速验证命令链路与输出是否正确。
# 实际逻辑复用 run_tests.sh --quick，因此自动拥有其全部能力：
#   参数可配置 / 每 case 独立归档 / 日志与结果拆分 / 硬盘信息采集 /
#   results.tsv / --resume / --rerun-failed / --dry-run / --suite 等。
#
# 用法(与 run_tests.sh 一致，无需自己加 --quick):
#   sudo ./run_quick_tests.sh <deviceId> [case ...]
#   ./run_quick_tests.sh --list
#   sudo ./run_quick_tests.sh <deviceId> --dry-run
#   sudo ./run_quick_tests.sh <deviceId> --rerun-failed
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/run_tests.sh" --quick "$@"
