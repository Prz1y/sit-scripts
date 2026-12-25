#!/bin/bash
# FW + Driver Test Helper - runs on server
#
# Usage:
#   bash fw_test_helper.sh verify <output_dir>
#   bash fw_test_helper.sh flash-upgrade <img_dir> <output_dir>
#   bash fw_test_helper.sh flash-direct <img_path> <slot> <output_dir>
#   bash fw_test_helper.sh driver-install <output_dir>
#   bash fw_test_helper.sh driver-uninstall <output_dir>
#   bash fw_test_helper.sh baseline <output_dir>

set -e

FW_DIR=/root/C022014-C02202Q_FW_0x00020011
WXTOOL_ZIP="$FW_DIR/wxtool-3.7.4.zip"
WXTOOL_DIR=/root/wxtool
WXTOOL="$WXTOOL_DIR/wxtool-3.7.4/3.7.4/wxtool_x86"
DRV_ZIP="$FW_DIR/txgbe-1.3.5.1.zip"
DRV_BUILD_DIR=/root/txgbe_build

# Ensure wxtool is extracted (survives reboots since it's in /root/)
if [ ! -f "$WXTOOL" ]; then
    echo "Extracting wxtool..."
    mkdir -p "$WXTOOL_DIR"
    unzip -o "$WXTOOL_ZIP" -d "$WXTOOL_DIR" >/dev/null 2>&1
    chmod +x "$WXTOOL"
fi

BMC_IP="${BMC_IP:-192.168.1.100}"
BMC_USER=yfadmin
: "${BMC_PASS:?Set BMC_PASS env var}"

NIC_PCI=("81:00.0" "81:00.1" "83:00.0" "83:00.1" "a1:00.0" "a1:00.1")
NIC_IFACE=("ens4f0" "ens4f1" "ens5f0" "ens5f1" "ens6f0" "ens6f1")

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

ipmi_cmd() {
    ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus "$@"
}

# ========== Raw Terminal Capture ==========
# Every command gets raw output saved to <outdir>/<label>.log

capture_raw() {
    local outdir="$1"
    local label="$2"
    shift 2
    mkdir -p "$outdir"
    local logfile="$outdir/${label}.log"
    {
        echo "========== COMMAND: $* =========="
        echo "========== TIME: $(date) =========="
        echo ""
        "$@" 2>&1
        local rc=$?
        echo ""
        echo "========== EXIT_CODE: $rc =========="
        return $rc
    } | tee "$logfile"
    return ${PIPESTATUS[0]}
}

# ========== Verification ==========

verify_nic() {
    local OUTDIR="$1"
    mkdir -p "$OUTDIR"
    log_msg "Collecting NIC verification data..."

    # Dynamically discover txgbe interfaces (survives name reordering after reboots)
    local IFACES=($(ip -br link show 2>/dev/null | awk '/^ens/{print $1}' | sort))
    if [ ${#IFACES[@]} -eq 0 ]; then
        IFACES=(ens4f0 ens4f1 ens5f0 ens5f1 ens6f0 ens6f1)
    fi

    # Dynamically discover PCI addresses for RP1000
    local PCI_ADDRS=($(lspci -Dmm 2>/dev/null | awk -F'&' '/RP1000.*10GbE/{split($1,a," "); print a[1]}'))
    if [ ${#PCI_ADDRS[@]} -eq 0 ]; then
        PCI_ADDRS=(81:00.0 81:00.1 83:00.0 83:00.1 a1:00.0 a1:00.1)
    fi

    # 1. lspci - NIC raw
    local pci_args=""
    for pci in "${PCI_ADDRS[@]}"; do
        pci_args="$pci_args -s $pci"
    done
    capture_raw "$OUTDIR" "01_lspci_nic" sh -c "lspci -vvv $pci_args" || true

    # 2. lspci summary
    capture_raw "$OUTDIR" "02_lspci_summary" sh -c "lspci | grep -iE 'network|ethernet|infiniband'" || true

    # 3. ethtool per interface
    {
        echo "========== ethtool for all NIC interfaces =========="
        for iface in "${IFACES[@]}"; do
            echo ""
            echo ">>> $iface - ethtool"
            ethtool "$iface" 2>&1 || true
            echo ""
            echo ">>> $iface - ethtool -i"
            ethtool -i "$iface" 2>&1 || true
        done
    } > "$OUTDIR/03_ethtool.log" 2>&1
    log_msg "  ethtool saved"

    # 4. ip link
    capture_raw "$OUTDIR" "04_ip_link" ip -br link show || true

    # 5. ifconfig
    capture_raw "$OUTDIR" "05_ifconfig" ifconfig -a || true

    # 6. dmesg
    capture_raw "$OUTDIR" "06_dmesg" dmesg -T || true

    # 7. journalctl errors
    capture_raw "$OUTDIR" "07_journalctl_err" journalctl -p 3 --no-pager -n 100 || true

    # 8. BMC SEL
    capture_raw "$OUTDIR" "08_bmc_sel" ipmi_cmd sel elist || true

    # 9. FW summary (dynamic interface discovery, safe with set -e)
    {
        echo "========== FW Version Summary =========="
        echo "Date: $(date)"
        echo "Kernel: $(uname -r)"
        for iface in "${IFACES[@]}"; do
            fw=$(ethtool -i "$iface" 2>/dev/null | grep "firmware-version" | awk '{print $NF}')
            drv=$(ethtool -i "$iface" 2>/dev/null | grep "^driver:" | awk '{print $NF}')
            drvver=$(ethtool -i "$iface" 2>/dev/null | grep "^version:" | awk '{print $NF}')
            echo "$iface: driver=${drv:-N/A} driver_ver=${drvver:-N/A} fw=${fw:-N/A}"
        done
    } > "$OUTDIR/09_fw_summary.log" 2>&1 || true
    log_msg "  FW summary saved"

    # 10. driver info
    if lsmod | grep -q txgbe; then
        capture_raw "$OUTDIR" "10_modinfo_txgbe" modinfo txgbe || true
    fi

    # 11. lspci -t tree
    capture_raw "$OUTDIR" "11_lspci_tree" lspci -t || true

    log_msg "Verification complete -> $OUTDIR"
}

# ========== Flash Functions ==========

flash_upgrade() {
    local IMG_DIR="$1"
    local OUTDIR="$2"
    local WXIMG="$WXTOOL_DIR/wx_img"
    mkdir -p "$OUTDIR"

    rm -rf "$WXIMG"
    mkdir -p "$WXIMG"
    cp "$IMG_DIR"/*.img "$WXIMG/" 2>/dev/null || true
    cp "$IMG_DIR"/*.sig "$WXIMG/" 2>/dev/null || true

    log_msg "Flash upgrade: $(ls $WXIMG/)"

    cd "$WXTOOL_DIR"
    echo "0" | timeout 120 "$WXTOOL" upgrade 2>&1 | tee "$OUTDIR/00_flash_output.log" || true
    local RC=${PIPESTATUS[0]}
    cd - > /dev/null
    rm -rf "$WXIMG"
    log_msg "Flash exit code: $RC"
    return $RC
}

flash_direct() {
    local IMG_PATH="$1"
    local SLOT="$2"
    local OUTDIR="$3"
    mkdir -p "$OUTDIR"

    log_msg "Flash direct: $IMG_PATH -> $SLOT"

    echo "0" | timeout 120 "$WXTOOL" -F "$IMG_PATH" -s "$SLOT" -I 2>&1 \
        | tee "$OUTDIR/00_flash_output.log"
    local RC=${PIPESTATUS[0]}
    log_msg "Flash exit code: $RC"
    return $RC
}

# ========== Driver Functions ==========

driver_install() {
    local OUTDIR="$1"
    mkdir -p "$OUTDIR"

    log_msg "=== Driver Install ==="

    # Pre-install driver info
    capture_raw "$OUTDIR" "00_pre_modinfo" modinfo txgbe || true
    capture_raw "$OUTDIR" "00_pre_lsmod" sh -c "lsmod | grep txgbe" || true

    # Extract
    rm -rf "$DRV_BUILD_DIR"
    mkdir -p "$DRV_BUILD_DIR"
    capture_raw "$OUTDIR" "01_extract" unzip -o "$DRV_ZIP" -d "$DRV_BUILD_DIR"

    # Build
    local SRC_DIR="$DRV_BUILD_DIR/txgbe-1.3.5.1/src"
    cd "$SRC_DIR"
    capture_raw "$OUTDIR" "02_make" make \
        EXTRA_CFLAGS="-include /root/txgbe_compat.h \
        -Wno-error=incompatible-pointer-types \
        -DTXGBE_RECOVER_CHECK=0 \
        -DTXGBE_PCIE_RECOVER=0 \
        -DTXGBE_DIS_COMP_TIMEOUT=0"

    # Manually install the .ko (make install recompiles without our flags)
    local KO_FILE="$SRC_DIR/txgbe.ko"
    local KO_DEST="/lib/modules/$(uname -r)/kernel/drivers/net/ethernet/netswift/txgbe/"
    mkdir -p "$KO_DEST"
    capture_raw "$OUTDIR" "03_install" sh -c "cp $KO_FILE $KO_DEST/ && depmod -a && echo 'Driver installed successfully'"

    # Reload driver
    capture_raw "$OUTDIR" "04_rmmod" rmmod txgbe 2>&1 || true
    sleep 2
    capture_raw "$OUTDIR" "05_modprobe" modprobe txgbe
    sleep 2

    # Post-install driver info
    capture_raw "$OUTDIR" "06_post_modinfo" modinfo txgbe || true
    capture_raw "$OUTDIR" "06_post_lsmod" sh -c "lsmod | grep txgbe" || true

    cd - > /dev/null
    log_msg "Driver install complete"
}

driver_uninstall() {
    local OUTDIR="$1"
    mkdir -p "$OUTDIR"

    log_msg "=== Driver Uninstall ==="

    # Pre-uninstall info
    capture_raw "$OUTDIR" "00_pre_modinfo" modinfo txgbe || true

    # Remove custom driver
    capture_raw "$OUTDIR" "01_rmmod" rmmod txgbe 2>&1 || true
    sleep 2

    local SRC_DIR="$DRV_BUILD_DIR/txgbe-1.3.5.1/src"
    if [ -f "$SRC_DIR/Makefile" ]; then
        cd "$SRC_DIR"
        capture_raw "$OUTDIR" "02_make_uninstall" make uninstall 2>&1 || true
        cd - > /dev/null
    fi

    # Reload original driver
    capture_raw "$OUTDIR" "03_modprobe_orig" modprobe txgbe 2>&1 || true
    sleep 2

    # Post-uninstall info
    capture_raw "$OUTDIR" "04_post_modinfo" modinfo txgbe || true
    capture_raw "$OUTDIR" "04_post_lsmod" sh -c "lsmod | grep txgbe" || true

    log_msg "Driver uninstall complete"
}

# ========== Baseline ==========

collect_baseline() {
    local OUTDIR="$1"
    mkdir -p "$OUTDIR"
    log_msg "Collecting baseline..."
    verify_nic "$OUTDIR"
    capture_raw "$OUTDIR" "12_dmidecode" dmidecode -t baseboard -t system || true
    capture_raw "$OUTDIR" "13_uname" uname -a || true
    log_msg "Baseline saved to $OUTDIR"
}

# ========== Main Entry ==========

case "${1:-}" in
    verify)       verify_nic "${2:-/tmp/fw_test_verify}" ;;
    flash-upgrade) flash_upgrade "${2:-.}" "${3:-/tmp/fw_test_flash}" ;;
    flash-direct)  flash_direct "${2:-}" "${3:-81:00.0}" "${4:-/tmp/fw_test_flash}" ;;
    driver-install)  driver_install "${2:-/tmp/fw_test_driver}" ;;
    driver-uninstall) driver_uninstall "${2:-/tmp/fw_test_driver}" ;;
    baseline)     collect_baseline "${2:-/tmp/fw_test_baseline}" ;;
    *)
        echo "Usage: $0 {verify|flash-upgrade|flash-direct|driver-install|driver-uninstall|baseline} [args...]"
        exit 1
        ;;
esac
