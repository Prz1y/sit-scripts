#!/bin/bash
# =============================================================================
# 快速验证公共函数（薄壳）
# -----------------------------------------------------------------------------
# 直接复用规范版 test_script/_common.sh，保证 run_case 的行为(拆分归档 .log/.result、
# DRY_RUN、CONTINUE_ON_FAIL、fill、trap 汇总、bash 守卫等)与正式测试完全一致，
# 避免两份实现漂移。快速验证的"每 case 只跑 1 组合、runtime=10s"由本目录下各 case 脚本决定。
# =============================================================================

# BASH_SOURCE[0] 指向本文件；定位到仓库根下的规范 _common.sh
_QUICK_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_QUICK_COMMON_DIR}/../test_script/_common.sh"
