#!/bin/bash
# 测试名称: NVMe硬盘状态指示灯检查
# 被测设备: 天翼云紫金SSD (大普定制 3.2T+6.4T)
# 用例来源: 天翼云SSD&HDD测试用例_V1.6 B30~G39
# 服务器: 运行前用环境变量传入 BMC 地址与账号（见包内使用手册），脚本内不保存任何凭据
#
# 硬件实测结论 (2026-06-10 交互式验证):
#   - Location LED: BDF方式 (raw 0x3a 0x41 0x01) 全模式可用
#       0x00=灭, 0x01=常亮(蓝色), 0x02=1Hz闪烁, 0x03=2Hz闪烁, 0x04=4Hz闪烁
#   - Fault LED: BDF方式 (raw 0x3a 0x41 0x02) 返回 rsp=0xff, 硬件不支持
#   - 背板方式 (raw 0x3a 0x36) 仅对SATA盘位有效, NVMe必须用BDF方式
#   - 注意: 闪烁模式逐个盘测试, 两个盘同时设闪烁会导致观察混淆
#   - 盘位映射: nvme2(a9:00.0)=3.2T, nvme3(aa:00.0)=6.4T
#
# 平台复测 (2026-11-03 浪潮 IR5280H3, OS 10.8.149.134 + BMC 10.8.149.181, AST2600 FW 1.45):
#   - Location LED: BDF set/query 全4盘可用; 2Hz 单盘实测闪烁正常
#   - Fault LED: BDF set/query 可用, 常亮与 2Hz 单盘实测均正常 —— 与紫金 Suma rsp=0xff 结论不同,
#     亦与"厂商称不支持"口径不一致, 以 2026-11-03 实测为准
#   - Fault 模式表同 Location (0x00灭/0x01常亮/0x02=1Hz/0x03=2Hz/0x04=4Hz), 无 0.5Hz 档
#   - export FAULT_LED_SUPPORTED=1 后: 用例3/8/9 实测 Fault 灯效, 用例7/10 按用例原文驱动 Fault 灯
#
# !!! 关键工程结论 (2026-11-03 与用户联合定位): BMC 对背靠背连发的点灯命令会丢命令
#     (rc=0 且查询回显正常 = 影子状态, 但背板 CPLD 不执行, 典型表现为隔盘丢失)。
#     单条命令之间间隔 >=1s 即稳定。v1.2 起 led_bdf/led_bdf_query 内置强制间隔,
#     任何新的点灯调用不要再绕过这两个函数。
#
# 版本: v1.2 (2026-11-03) 点灯命令内置 >=1s 间隔, 修复批量连发丢命令
#       v1.1 (2026-11-03) 新增 FAULT_LED_SUPPORTED 开关
#       v1.0 (2026-06 紫金) Fault SKIP 逻辑保留为默认
#
# IPMI 命令:
#   BDF 点灯: raw 0x3a 0x41 <LedType> <LedMode> <Bus> <Dev> <Func>
#   BDF 查灯: raw 0x3a 0x42 <LedType> <Bus> <Dev> <Func>
#   LedType: 0x01=Location LED, 0x02=Fault LED
#   LedMode: 0x00=灭, 0x01=常亮, 0x02=1Hz, 0x03=2Hz, 0x04=4Hz
#
# 覆盖用例及结果:
#   1. 状态指示灯_位置检查              -> 人工观察
#   2. 状态指示灯_正常功能检查          -> 观察默认LED状态
#   3. 状态指示灯_故障功能检查          -> Fault常亮逐盘 (FAULT_LED_SUPPORTED=1) / SKIP
#   4. 状态指示灯_定位功能检查          -> BDF Location LED 常亮
#   5. OS_硬盘在位，工作正常            -> 观察默认状态
#   6. OS_硬盘处于正常读写状态          -> 启动IO, 观察Active闪烁
#   7. OS_被OS定位或正处于热插过程中    -> Fault 2Hz闪烁 (FAULT_LED_SUPPORTED=1, 用例原文) /
#                                          Location 2Hz替代 (默认, Fault不支持平台)
#   8. OS_已经完成热拔出过程，允许拔出  -> Fault 1Hz近似0.5Hz (FAULT_LED_SUPPORTED=1) / SKIP
#   9. OS_硬盘故障                     -> Fault常亮 (FAULT_LED_SUPPORTED=1) / SKIP
#  10. BMC_硬盘被定位                  -> Fault 2Hz + Location常亮 双记录 (Fault启用时) /
#                                          Location常亮 (默认)

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESULT_DIR="${SCRIPT_DIR}/nvme_led_status_result_$(date +%Y%m%d_%H%M%S)"
RUN_LOG="${RESULT_DIR}/run_log.txt"
RESULT_SUMMARY="${RESULT_DIR}/result_summary.log"

# ===== 配置 =====
BMC_IP="${BMC_IP:?请先执行: export BMC_IP=<BMC管理地址>}"
BMC_USER="${BMC_USER:?请先执行: export BMC_USER=<BMC用户名>}"
BMC_PASS="${BMC_PASS:?请先执行: export BMC_PASS=<BMC密码>}"
# 本平台(134/181, 2026-11-03实测)Fault灯可控: export FAULT_LED_SUPPORTED=1
FAULT_LED_SUPPORTED="${FAULT_LED_SUPPORTED:-0}"
DRYRUN="${1:-}"

# ===== 工具 =====
IPMI=$(which ipmitool 2>/dev/null)
FIO=$(which fio 2>/dev/null)
DD=$(which dd 2>/dev/null)

IPMI_CMD="${IPMI} -I lanplus -H ${BMC_IP} -U ${BMC_USER} -P ${BMC_PASS}"

# ===== 全局状态 =====
declare -A TEST_RESULTS
declare -A DEV_INFO
NVME_DEVICES=()

# ===== 日志 =====
log_msg()    { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${RUN_LOG}"; }
log_info()   { log_msg "INFO  $*"; }
log_warn()   { log_msg "WARN  $*"; }
log_step()   { log_msg "STEP  $*"; }
log_result() {
    local tn="$1" r="$2" note="${3:-}"
    TEST_RESULTS["${tn}"]="${r}"
    [ -n "$note" ] && log_msg "RESULT ${tn}: ${r} | ${note}" || log_msg "RESULT ${tn}: ${r}"
}

# ===== 初始化 =====
init() {
    mkdir -p "${RESULT_DIR}"
    :> "${RUN_LOG}"
    log_info "=========================================="
    log_info "NVMe 硬盘状态指示灯检查 - 开始"
    log_info "时间: $(date '+%Y-%m-%d %H:%M:%S')"
    log_info "BMC: ${BMC_IP}"
    log_info "结果目录: ${RESULT_DIR}"
    if [ "${FAULT_LED_SUPPORTED}" = "1" ]; then
        log_info "LED: BDF Location OK | Fault OK (本平台实测可用, FAULT_LED_SUPPORTED=1)"
    else
        log_info "LED: BDF Location OK | Fault 未启用 (export FAULT_LED_SUPPORTED=1 可启用)"
    fi
    log_info "=========================================="
    echo ""
    if [ -z "${IPMI}" ]; then
        log_warn "ipmitool not found, BMC LED control disabled"
    fi
}

# ===== 设备发现 =====
discover_devices() {
    log_info "探测 NVMe 设备..."
    for ctrl in /sys/class/nvme/nvme*; do
        [ -d "$ctrl" ] || continue
        local name=$(basename "$ctrl")
        local bdf=$(readlink "$ctrl" | sed -n 's/.*\(0000:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]\.[0-9a-f]\).*/\1/p')
        if [ -z "$bdf" ]; then
            log_warn "${name}: BDF parse failed"
            continue
        fi
        local bus=$(echo "$bdf" | cut -d: -f2)
        local dev=$(echo "$bdf" | cut -d: -f3 | cut -d. -f1)
        local func=$(echo "$bdf" | cut -d. -f2)
        local model=$(cat "${ctrl}/model" 2>/dev/null | xargs)
        local serial=$(cat "${ctrl}/serial" 2>/dev/null | xargs)
        local blkdev=$(ls /dev/${name}n1 2>/dev/null || echo "N/A")

        NVME_DEVICES+=("${name}")
        DEV_INFO["${name}_bdf"]="${bdf}"
        DEV_INFO["${name}_bus"]="${bus}"
        DEV_INFO["${name}_dev"]="${dev}"
        DEV_INFO["${name}_func"]="${func}"
        DEV_INFO["${name}_model"]="${model}"
        DEV_INFO["${name}_serial"]="${serial}"
        DEV_INFO["${name}_blkdev"]="${blkdev}"

        log_info "${name}: BDF=${bdf} Bus=0x${bus} Model=${model}"
    done
    log_info "发现 ${#NVME_DEVICES[@]} 个 NVMe 设备"
    return 0
}

# ===== IPMI LED 控制 (BDF方式) =====
# led_bdf <ctrl_name> <loc|fault> <off|on|1hz|2hz|4hz>
led_bdf() {
    local ctrl="$1" ltype="$2" mode="$3"
    local type_byte mode_byte
    case "$ltype" in
        loc)   type_byte="0x01" ;;
        fault) type_byte="0x02" ;;
        *)     return 1 ;;
    esac
    case "$mode" in
        off) mode_byte="0x00" ;;
        on)  mode_byte="0x01" ;;
        1hz) mode_byte="0x02" ;;
        2hz) mode_byte="0x03" ;;
        4hz) mode_byte="0x04" ;;
        *)   return 1 ;;
    esac

    local bus="${DEV_INFO["${ctrl}_bus"]}"
    local dev="${DEV_INFO["${ctrl}_dev"]}"
    local func="${DEV_INFO["${ctrl}_func"]}"

    if [ "${DRYRUN}" = "--dryrun" ]; then
        log_info "DRYRUN: ipmitool raw 0x3a 0x41 ${type_byte} ${mode_byte} 0x${bus} 0x${dev} 0x${func}"
        return 0
    fi
    local result
    result=$(${IPMI_CMD} raw 0x3a 0x41 "${type_byte}" "${mode_byte}" "0x${bus}" "0x${dev}" "0x${func}" 2>&1)
    local ret=$?
    log_info "BDF ${ctrl} ${ltype}=${mode}: ret=${ret} result=${result}"
    # 强制间隔: 防止连发丢命令 (2026-11-03 实测, 见文件头)
    sleep 1
    return $ret
}

# 查询 BDF LED 状态
led_bdf_query() {
    local ctrl="$1" ltype="$2"
    local type_byte
    case "$ltype" in loc) type_byte="0x01" ;; fault) type_byte="0x02" ;; *) return 1 ;; esac
    local bus="${DEV_INFO["${ctrl}_bus"]}"
    local dev="${DEV_INFO["${ctrl}_dev"]}"
    local func="${DEV_INFO["${ctrl}_func"]}"

    if [ "${DRYRUN}" = "--dryrun" ]; then
        log_info "DRYRUN: ipmitool raw 0x3a 0x42 ${type_byte} 0x${bus} 0x${dev} 0x${func}"
        return 0
    fi
    local result
    result=$(${IPMI_CMD} raw 0x3a 0x42 "${type_byte}" "0x${bus}" "0x${dev}" "0x${func}" 2>&1)
    log_info "Query ${ctrl} ${ltype}: ${result}"
    # 强制间隔: 防止连发丢命令 (2026-11-03 实测, 见文件头)
    sleep 1
}

# 关闭所有 Location/Fault LED
led_all_off() {
    log_info "关闭所有 Location/Fault LED..."
    for ctrl in "${NVME_DEVICES[@]}"; do
        led_bdf "$ctrl" "loc" "off" || true
        if [ "${FAULT_LED_SUPPORTED}" = "1" ]; then
            led_bdf "$ctrl" "fault" "off" || true
        fi
    done
    sleep 1
}

# ===== 交互 =====
prompt_user() {
    local title="$1" expected="$2" test_name="$3" skip_opt="${4:-}"
    echo ""
    echo "=========================================="
    echo "  ${title}"
    echo "=========================================="
    echo "  预期: ${expected}"
    echo ""
    if [ -n "$skip_opt" ]; then
        read -r -p "  输入 y=通过 n=失败 s=跳过 q=退出: " resp
    else
        read -r -p "  输入 y=通过 n=失败 q=退出: " resp
    fi
    case "${resp}" in
        y|Y) log_result "${test_name}" "PASS"; return 0 ;;
        n|N) log_result "${test_name}" "FAIL"; return 1 ;;
        s|S) log_result "${test_name}" "SKIP"; return 2 ;;
        q|Q) log_info "用户退出"; exit 0 ;;
        *)   log_result "${test_name}" "UNKNOWN"; return 3 ;;
    esac
}

# ===== 用例1: 位置检查 =====
test_01_position() {
    log_step "===== 用例1: 状态指示灯_位置检查 ====="
    log_info "每个硬盘必须提供2个状态指示灯(Active+Fault)，位于硬盘托架上"
    for ctrl in "${NVME_DEVICES[@]}"; do
        log_info "${ctrl} (${DEV_INFO["${ctrl}_model"]}) BDF=${DEV_INFO["${ctrl}_bdf"]}"
    done
    prompt_user "用例1: 每个NVMe硬盘托架上是否有2个指示灯?" \
        "每个盘有2个指示灯(Active+Fault)" "01_position_check"
}

# ===== 用例2: 正常功能 =====
test_02_normal() {
    log_step "===== 用例2: 状态指示灯_正常功能检查 ====="
    led_all_off
    log_info "预期: Active灯(绿色)常亮, Fault灯常灭"
    prompt_user "用例2: 所有NVMe硬盘指示灯是否显示正常工作状态?" \
        "Active灯(绿)常亮, Fault灯灭" "02_normal_function"
}

# ===== 用例3: 故障功能 =====
test_03_fault() {
    log_step "===== 用例3: 状态指示灯_故障功能检查 ====="
    if [ "${FAULT_LED_SUPPORTED}" != "1" ]; then
        log_warn "Fault LED 未启用 (本项需 export FAULT_LED_SUPPORTED=1; 紫金Suma平台实测不支持)"
        log_result "03_fault_function" "SKIP" "Fault LED not enabled on this platform"
        return 0
    fi
    log_info "用例原文: 故障灯为背板CPLD控制, 可否通过BMC模拟 —— 本平台实测 BMC raw 可控 Fault 灯"
    led_all_off
    for ctrl in "${NVME_DEVICES[@]}"; do
        log_info "点亮 ${ctrl} Fault LED (常亮)..."
        led_bdf_query "$ctrl" "fault"
        led_bdf "$ctrl" "fault" "on"
        sleep 1
        led_bdf_query "$ctrl" "fault"
        prompt_user "用例3: ${ctrl} Fault灯(黄/橙/红)是否常亮?" \
            "${ctrl}: Fault灯常亮" "03_fault_${ctrl}" "skip"
        led_bdf "$ctrl" "fault" "off"
    done
}

# ===== 用例4: 定位功能 =====
test_04_locate() {
    log_step "===== 用例4: 状态指示灯_定位功能检查 ====="
    log_info "BDF Location LED 常亮, 逐个盘测试"
    led_all_off

    for ctrl in "${NVME_DEVICES[@]}"; do
        log_info "点亮 ${ctrl} Location LED (常亮)..."
        led_bdf_query "$ctrl" "loc"
        led_bdf "$ctrl" "loc" "on"
        sleep 1
        led_bdf_query "$ctrl" "loc"

        prompt_user "用例4: ${ctrl} (${DEV_INFO["${ctrl}_model"]}) 定位灯(蓝色)是否亮起?" \
            "${ctrl}: 定位灯亮起" "04_locate_${ctrl}" "skip"

        led_bdf "$ctrl" "loc" "off"
    done
}

# ===== 用例5: OS 在位正常 =====
test_05_os_present() {
    log_step "===== 用例5: OS_硬盘在位，工作正常 ====="
    log_info "预期: Active灯(绿色)常亮, Fault灯常灭"
    led_all_off
    prompt_user "用例5: 所有NVMe盘 Active灯(绿)常亮 + Fault灯灭?" \
        "Active灯(绿)常亮, Fault灯灭" "05_os_disk_present"
}

# ===== 用例6: OS 正常读写 =====
test_06_os_io() {
    log_step "===== 用例6: OS_硬盘处于正常读写状态 ====="
    log_info "启动后台IO, 观察Active灯闪烁"
    led_all_off

    if [ "${DRYRUN}" = "--dryrun" ]; then
        log_info "DRYRUN: would start fio on all NVMe devices"
    else
        for ctrl in "${NVME_DEVICES[@]}"; do
            local blkdev="${DEV_INFO["${ctrl}_blkdev"]}"
            if [ -b "$blkdev" ]; then
                log_info "启动 ${ctrl} (${blkdev}) 后台随机读 (120s)..."
                if [ -n "${FIO}" ]; then
                    ${FIO} --name=led_io_${ctrl} --filename="${blkdev}" \
                        --rw=randread --bs=4k --numjobs=4 --iodepth=32 \
                        --ioengine=libaio --direct=1 --time_based --runtime=120 \
                        --size=100% > /dev/null 2>&1 &
                else
                    ${DD} if="${blkdev}" of=/dev/null bs=1M count=10000 2>/dev/null &
                fi
            fi
        done
        sleep 3
        log_info "IO已启动(120s), 请立即观察指示灯..."
    fi

    prompt_user "用例6: 所有NVMe盘 Active灯(绿色)是否闪烁?" \
        "Active灯(绿)闪烁, Fault灯灭" "06_os_disk_io"

    for ctrl in "${NVME_DEVICES[@]}"; do
        pkill -9 -f "led_io_${ctrl}" 2>/dev/null || true
    done
    sleep 1
    log_info "IO已停止"
}

# ===== 用例7: OS 定位/热插 =====
test_07_os_locating() {
    log_step "===== 用例7: OS_被OS定位或正处于热插过程中 ====="
    log_info "用例原文预期: Active常亮 + Fault灯 2Hz闪烁"
    log_info "注意: 逐个盘测试, 避免同时闪烁导致观察混淆"
    led_all_off

    if [ "${FAULT_LED_SUPPORTED}" = "1" ]; then
        for ctrl in "${NVME_DEVICES[@]}"; do
            log_info "设置 ${ctrl} Fault LED = 2Hz闪烁 (按用例原文驱动)..."
            led_bdf "$ctrl" "fault" "2hz"
            sleep 1
            led_bdf_query "$ctrl" "fault"

            prompt_user "用例7: ${ctrl} Active灯常亮 + Fault灯是否2Hz闪烁?" \
                "${ctrl}: Fault灯2Hz闪烁" "07_os_locating_${ctrl}" "skip"

            led_bdf "$ctrl" "fault" "off"
        done
    else
        log_info "Fault LED 不支持, 以 Location LED 2Hz闪烁 替代观察 (备注注明)"
        for ctrl in "${NVME_DEVICES[@]}"; do
            log_info "设置 ${ctrl} Location LED = 2Hz闪烁..."
            led_bdf "$ctrl" "loc" "2hz"
            sleep 1
            led_bdf_query "$ctrl" "loc"

            prompt_user "用例7: ${ctrl} 定位灯是否2Hz快速闪烁(蓝色)?" \
                "${ctrl}: 定位灯2Hz闪烁(蓝色)" "07_os_locating_${ctrl}" "skip"

            led_bdf "$ctrl" "loc" "off"
        done
    fi
}

# ===== 用例8: OS 热拔出完成 =====
test_08_os_removal() {
    log_step "===== 用例8: OS_已经完成热拔出过程，允许拔出 ====="
    if [ "${FAULT_LED_SUPPORTED}" != "1" ]; then
        log_warn "预期 Active灭 + Fault 0.5Hz闪烁, Fault LED 未启用"
        log_result "08_os_removal_ready" "SKIP" "Fault LED not enabled on this platform"
        return 0
    fi
    log_warn "用例预期 Fault 0.5Hz闪烁; 本平台模式表仅 1/2/4Hz, 以 1Hz 近似观察, 备注注明频率差异"
    log_warn "Active灭 部分来自真实热拔出流程, 见热插拔用例记录; 本项仅驱动 Fault 灯效"
    led_all_off
    for ctrl in "${NVME_DEVICES[@]}"; do
        log_info "设置 ${ctrl} Fault LED = 1Hz闪烁 (近似用例0.5Hz)..."
        led_bdf "$ctrl" "fault" "1hz"
        sleep 1
        led_bdf_query "$ctrl" "fault"

        prompt_user "用例8: ${ctrl} Fault灯是否慢速闪烁(1Hz, 近似用例0.5Hz)?" \
            "${ctrl}: Fault灯慢速闪烁(1Hz近似)" "08_os_removal_${ctrl}" "skip"

        led_bdf "$ctrl" "fault" "off"
    done
}

# ===== 用例9: OS 硬盘故障 =====
test_09_os_fault() {
    log_step "===== 用例9: OS_硬盘故障 ====="
    if [ "${FAULT_LED_SUPPORTED}" != "1" ]; then
        log_warn "预期 Fault灯常亮, Fault LED 未启用"
        log_result "09_os_fault" "SKIP" "Fault LED not enabled on this platform"
        return 0
    fi
    log_info "以 BMC raw 驱动 Fault 常亮模拟故障指示 (Active常亮或常灭均为用例允许)"
    led_all_off
    for ctrl in "${NVME_DEVICES[@]}"; do
        log_info "点亮 ${ctrl} Fault LED (常亮)..."
        led_bdf "$ctrl" "fault" "on"
        sleep 1
        led_bdf_query "$ctrl" "fault"

        prompt_user "用例9: ${ctrl} Fault灯是否常亮(黄/橙/红)?" \
            "${ctrl}: Fault灯常亮" "09_os_fault_${ctrl}" "skip"

        led_bdf "$ctrl" "fault" "off"
    done
}

# ===== 用例10: BMC 定位 =====
test_10_bmc_locate() {
    log_step "===== 用例10: BMC_硬盘被定位 ====="
    log_info "用例原文预期: 通过BMC点定位灯成功; Active灯(绿)常亮 + Fault灯闪烁"
    led_all_off

    for ctrl in "${NVME_DEVICES[@]}"; do
        if [ "${FAULT_LED_SUPPORTED}" = "1" ]; then
            log_info "BMC定位 ${ctrl} - Fault LED 2Hz (用例原文灯效)..."
            led_bdf "$ctrl" "fault" "2hz"
            sleep 1
            prompt_user "用例10: ${ctrl} Fault灯是否闪烁(用例原文定位灯效)?" \
                "${ctrl}: Fault灯闪烁" "10_bmc_locate_fault_${ctrl}" "skip"
            led_bdf "$ctrl" "fault" "off"
        fi

        log_info "BMC定位 ${ctrl} - Location LED 常亮 (BDF蓝色定位灯)..."
        led_bdf "$ctrl" "loc" "on"
        sleep 1
        prompt_user "用例10: ${ctrl} Location灯(蓝色)是否亮起?" \
            "${ctrl}: Location灯亮" "10_bmc_locate_${ctrl}" "skip"
        led_bdf "$ctrl" "loc" "off"
    done
}

# ===== 汇总 =====
generate_summary() {
    log_step "===== 测试结果汇总 ====="
    local pass=0 fail=0 skip=0 unk=0

    {
        echo "===== NVMe LED Status Indicator Test Summary ====="
        echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "BMC: ${BMC_IP}"
        echo "Devices: ${NVME_DEVICES[*]}"
        echo "LED: BDF Location=OK(off/on/1Hz/2Hz/4Hz)  Fault=NOT_SUPPORTED"
        echo ""
        printf "%-45s %s\n" "TestCase" "Result"
        echo "-----------------------------------------------------------"
    } >> "${RESULT_SUMMARY}"

    for key in $(printf '%s\n' "${!TEST_RESULTS[@]}" | sort); do
        local r="${TEST_RESULTS[$key]}"
        printf "%-45s %s\n" "${key}" "${r}" >> "${RESULT_SUMMARY}"
        case "$r" in PASS) pass=$((pass+1)) ;; FAIL) fail=$((fail+1)) ;; SKIP) skip=$((skip+1)) ;; *) unk=$((unk+1)) ;; esac
    done

    {
        echo "-----------------------------------------------------------"
        echo "PASS=${pass}  FAIL=${fail}  SKIP=${skip}  UNKNOWN=${unk}"
        echo ""
    } >> "${RESULT_SUMMARY}"

    if [ "$fail" -eq 0 ] && [ "$unk" -eq 0 ]; then
        echo "[OVERALL] PASS" >> "${RESULT_SUMMARY}"
    elif [ "$fail" -gt 0 ]; then
        echo "[OVERALL] FAIL" >> "${RESULT_SUMMARY}"
    else
        echo "[OVERALL] INCOMPLETE" >> "${RESULT_SUMMARY}"
    fi

    log_info "PASS=${pass} FAIL=${fail} SKIP=${skip} UNKNOWN=${unk}"
    log_info "结果: ${RESULT_SUMMARY}"
}

# ===== 系统信息 =====
collect_sysinfo() {
    log_step "===== 系统信息 ====="
    {
        echo "===== NVMe Device Info ====="
        for ctrl in "${NVME_DEVICES[@]}"; do
            echo ""
            echo "--- ${ctrl} ---"
            echo "BDF:       ${DEV_INFO["${ctrl}_bdf"]}"
            echo "Bus:       0x${DEV_INFO["${ctrl}_bus"]}"
            echo "Model:     ${DEV_INFO["${ctrl}_model"]}"
            echo "Serial:    ${DEV_INFO["${ctrl}_serial"]}"
            echo "BlockDev:  ${DEV_INFO["${ctrl}_blkdev"]}"
        done
    } > "${RESULT_DIR}/nvme_device_info.log"

    dmesg > "${RESULT_DIR}/dmesg.log" 2>&1 || true
    ${IPMI_CMD} sel elist > "${RESULT_DIR}/sel.log" 2>&1 || true
    if [ -f /var/log/messages ]; then
        cat /var/log/messages > "${RESULT_DIR}/messages.log" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cat /var/log/syslog > "${RESULT_DIR}/messages.log" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --no-pager > "${RESULT_DIR}/messages.log" 2>/dev/null || true
    fi
}

cleanup() {
    log_info "恢复LED默认状态..."
    led_all_off
}

# ===== 主函数 =====
main() {
    if [ "${DRYRUN}" = "--dryrun" ]; then
        echo "=== DRYRUN MODE ==="
        echo "BMC: ${BMC_IP}"
        echo ""
    fi

    init
    discover_devices
    collect_sysinfo

    echo ""
    echo "=========================================="
    echo "  NVMe 硬盘状态指示灯检查"
    echo "  BMC: ${BMC_IP}  |  设备: ${#NVME_DEVICES[@]}个"
    echo ""
    echo "  Location LED: BDF方式 全模式可用 (灭/常亮/1Hz/2Hz/4Hz)"
    if [ "${FAULT_LED_SUPPORTED}" = "1" ]; then
        echo "  Fault LED:    本平台实测可用 (2026-11-03), 用例3/8/9 实测, 用例7/10 按原文驱动"
    else
        echo "  Fault LED:    未启用 (export FAULT_LED_SUPPORTED=1 启用; 紫金Suma平台不支持)"
        echo "  用例3/8/9:     SKIP"
    fi
    echo ""
    echo "  注意: 闪烁模式逐个盘测试, 同时设两个盘会混淆"
    echo "=========================================="
    echo ""
    read -r -p "按 Enter 开始测试..."

    test_01_position
    test_02_normal
    test_03_fault
    test_04_locate
    test_05_os_present
    test_06_os_io
    test_07_os_locating
    test_08_os_removal
    test_09_os_fault
    test_10_bmc_locate

    cleanup
    generate_summary

    log_info "=========================================="
    log_info "测试完成"
    log_info "结果目录: ${RESULT_DIR}"
    log_info "运行日志: ${RUN_LOG}"
    log_info "结果汇总: ${RESULT_SUMMARY}"
    log_info "=========================================="
}

main
