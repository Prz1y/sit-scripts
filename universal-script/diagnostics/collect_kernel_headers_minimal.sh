#!/usr/bin/env bash

set -euo pipefail

INPUT_DIR=""
OUTPUT_DIR=""
TARGET_ARCH=""
FORCE=0
WITH_CONFIG=0

log() {
    echo "[INFO] $*"
}

warn() {
    echo "[WARN] $*" >&2
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage:
  collect-kernel-headers-minimal.sh -i INPUT_DIR -o OUTPUT_DIR [options]

Required:
  -i, --input-dir DIR
      Kernel build/header directory to collect from.

  -o, --output-dir DIR
      Output directory.

Options:
  -a, --arch ARCH
      Copy only selected arch directory.

      Example:
        -a arm64

      Then only these paths are copied:
        arch/arm64
        arch/Kconfig

      If not specified, the whole arch directory is copied.

  -f, --force
      Remove output directory if it already exists.

  --with-config
      Also copy .config if it exists.

  -h, --help
      Show this help.

Collects:

  arch
    or with -a ARCH:
      arch/ARCH
      arch/Kconfig

  include
  Kbuild
  Kconfig
  kernel/bounds.s
  Makefile
  Module.symvers
  scripts
  tools

Notes:
  Kbuild, Kconfig and Makefile are copied from resolved real source files.
  arch, scripts and tools directories are copied with symlinks resolved.
  Build artifacts like *.o, *.o.cmd, *.ko, *.mod.c are removed after copy.
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -i|--input-dir)
                INPUT_DIR="${2:-}"
                [[ -n "$INPUT_DIR" ]] || die "Missing value for $1"
                shift 2
                ;;
            -o|--output-dir)
                OUTPUT_DIR="${2:-}"
                [[ -n "$OUTPUT_DIR" ]] || die "Missing value for $1"
                shift 2
                ;;
            -a|--arch)
                TARGET_ARCH="${2:-}"
                [[ -n "$TARGET_ARCH" ]] || die "Missing value for $1"
                shift 2
                ;;
            -f|--force)
                FORCE=1
                shift
                ;;
            --with-config)
                WITH_CONFIG=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "Unknown argument: $1"
                ;;
        esac
    done
}

realpath_portable() {
    local p="$1"

    if command -v realpath >/dev/null 2>&1; then
        realpath "$p"
    elif command -v readlink >/dev/null 2>&1; then
        readlink -f "$p"
    else
        die "Neither realpath nor readlink is available"
    fi
}

validate_arch_name() {
    local a="$1"

    [[ -n "$a" ]] || return 0

    case "$a" in
        */*|.*|*..*|"")
            die "Invalid arch name: $a"
            ;;
    esac

    if [[ ! "$a" =~ ^[A-Za-z0-9_+-]+$ ]]; then
        die "Invalid arch name: $a"
    fi
}

validate_args() {
    [[ -n "$INPUT_DIR" ]] || die "Missing --input-dir"
    [[ -n "$OUTPUT_DIR" ]] || die "Missing --output-dir"

    [[ -d "$INPUT_DIR" ]] || die "Input directory does not exist: $INPUT_DIR"

    validate_arch_name "$TARGET_ARCH"

    INPUT_DIR="$(realpath_portable "$INPUT_DIR")"

    if [[ -n "$TARGET_ARCH" ]]; then
        [[ -d "$INPUT_DIR/arch/$TARGET_ARCH" ]] || die "Arch directory does not exist: arch/$TARGET_ARCH"
    fi

    if [[ -e "$OUTPUT_DIR" ]]; then
        if [[ "$FORCE" -eq 1 ]]; then
            log "Remove existing output directory: $OUTPUT_DIR"
            rm -rf "$OUTPUT_DIR"
        else
            die "Output directory already exists: $OUTPUT_DIR. Use -f to overwrite."
        fi
    fi

    mkdir -p "$OUTPUT_DIR"
    OUTPUT_DIR="$(realpath_portable "$OUTPUT_DIR")"
}

copy_dir_as_is() {
    local rel="$1"
    local src="$INPUT_DIR/$rel"
    local dst="$OUTPUT_DIR/$rel"

    if [[ ! -d "$src" ]]; then
        warn "Skip missing directory: $rel"
        return 0
    fi

    log "Copy directory as-is: $rel"
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
}

copy_dir_resolved() {
    local rel="$1"
    local src="$INPUT_DIR/$rel"
    local dst="$OUTPUT_DIR/$rel"

    if [[ ! -e "$src" ]]; then
        warn "Skip missing directory: $rel"
        return 0
    fi

    if [[ ! -d "$src" ]]; then
        die "Expected directory but got non-directory: $rel"
    fi

    log "Copy directory with symlinks resolved: $rel"
    mkdir -p "$(dirname "$dst")"

    # 关键点：
    #   -aL 会递归复制目录，并把目录内部的符号链接替换为其目标文件/目录内容。
    cp -aL "$src" "$dst"
}

copy_file_as_is() {
    local rel="$1"
    local src="$INPUT_DIR/$rel"
    local dst="$OUTPUT_DIR/$rel"

    if [[ ! -e "$src" ]]; then
        warn "Skip missing file: $rel"
        return 0
    fi

    if [[ -d "$src" ]]; then
        die "Expected file but got directory: $rel"
    fi

    log "Copy file as-is: $rel"
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
}

copy_file_resolved() {
    local rel="$1"
    local src="$INPUT_DIR/$rel"
    local dst="$OUTPUT_DIR/$rel"
    local real_src=""

    if [[ ! -e "$src" ]]; then
        warn "Skip missing file: $rel"
        return 0
    fi

    if [[ -d "$src" ]]; then
        die "Expected file but got directory: $rel"
    fi

    real_src="$(realpath_portable "$src")"

    if [[ ! -f "$real_src" ]]; then
        die "Resolved target is not a regular file: $rel -> $real_src"
    fi

    log "Copy resolved file: $rel <- $real_src"
    mkdir -p "$(dirname "$dst")"

    cp "$real_src" "$dst"

    chmod --reference="$real_src" "$dst" 2>/dev/null || true
    touch -r "$real_src" "$dst" 2>/dev/null || true
}

copy_arch() {
    if [[ -z "$TARGET_ARCH" ]]; then
        copy_dir_resolved "arch"
        return 0
    fi

    log "Copy selected arch with symlinks resolved: $TARGET_ARCH"

    mkdir -p "$OUTPUT_DIR/arch"

    copy_dir_resolved "arch/$TARGET_ARCH"

    if [[ -e "$INPUT_DIR/arch/Kconfig" ]]; then
        copy_file_resolved "arch/Kconfig"
    else
        warn "Skip missing file: arch/Kconfig"
    fi
}

cleanup_build_artifacts() {
    log "Clean build artifacts from output"

    local dirs=(
        arch
        include
        scripts
        tools
        kernel
    )

    local d
    for d in "${dirs[@]}"; do
        [[ -d "$OUTPUT_DIR/$d" ]] || continue

        log "Clean artifacts under: $d"

        find "$OUTPUT_DIR/$d" \
            \( \
                -name "*.o" -o \
                -name "*.o.*" -o \
                -name "*.ko" -o \
                -name "*.ko.*" -o \
                -name "*.mod" -o \
                -name "*.mod.c" -o \
                -name "*.mod.o" -o \
                -name "*.mod.o.*" -o \
                -name "*.a" -o \
                -name "*.s" -o \
                -name "*.lst" -o \
                -name ".*.cmd" -o \
                -name "*.cmd" -o \
                -name "modules.order" -o \
                -name "modules.builtin" -o \
                -name "modules.builtin.modinfo" -o \
                -name "Module.markers" \
            \) \
            -type f \
            -print \
            -delete
    done

    # 保留 kernel/bounds.s
    # 因为上面的规则会删除 *.s，所以这里恢复一次。
    if [[ -f "$INPUT_DIR/kernel/bounds.s" ]]; then
        mkdir -p "$OUTPUT_DIR/kernel"
        cp -aL "$INPUT_DIR/kernel/bounds.s" "$OUTPUT_DIR/kernel/bounds.s"
        log "Restore required file: kernel/bounds.s"
    fi
}

collect_minimal_headers() {
    log "Collect minimal kernel header/build files from: $INPUT_DIR"

    copy_arch

    # include 暂时保持原样复制。
    # 如果你也希望 include 中的符号链接全部转成真实文件，
    # 可把下面这一行改成：
    #   copy_dir_resolved "include"
    copy_dir_resolved "include"

    copy_dir_resolved "scripts"
    copy_dir_resolved "tools"

    copy_file_resolved "Kbuild"
    copy_file_resolved "Kconfig"
    copy_file_resolved "Makefile"
    copy_file_resolved ".config"

    copy_file_as_is "Module.symvers"
    copy_file_as_is "kernel/bounds.s"

    if [[ "$WITH_CONFIG" -eq 1 ]]; then
        copy_file_as_is ".config"
    fi

    cleanup_build_artifacts
}

create_readme() {
    {
        echo "Minimal kernel headers/build directory"
        echo
        echo "Source:"
        echo "  $INPUT_DIR"
        echo
        echo "Collected:"
        if [[ -n "$TARGET_ARCH" ]]; then
            echo "  arch/$TARGET_ARCH"
            echo "  arch/Kconfig"
        else
            echo "  arch"
        fi
        echo "  include"
        echo "  Kbuild"
        echo "  Kconfig"
        echo "  kernel/bounds.s"
        echo "  Makefile"
        echo "  Module.symvers"
        echo "  scripts"
        echo "  tools"
        echo
        echo "Optional:"
        echo "  .config if --with-config was used"
        echo
        echo "Notes:"
        echo "  Kbuild, Kconfig and Makefile were copied from their resolved real source files."
        echo "  arch, scripts and tools directories were copied with symlinks resolved."
        echo "  They are normal directories/files in this output directory, not symlinks."
        echo
        echo "  Build artifacts were removed after copy."
        echo
        echo "Generated at:"
        echo "  $(date -Iseconds)"
    } > "$OUTPUT_DIR/README.txt"
}

main() {
    parse_args "$@"
    validate_args
    collect_minimal_headers
    create_readme

    log "Done: $OUTPUT_DIR"
    du -sh "$OUTPUT_DIR" 2>/dev/null || true

    log "Artifact check:"
    find "$OUTPUT_DIR" -name "*.o*" | wc -l | awk '{print "  *.o* files: " $1}'

    log "Symlink check:"
    find "$OUTPUT_DIR/arch" "$OUTPUT_DIR/scripts" "$OUTPUT_DIR/tools" -type l 2>/dev/null | wc -l | awk '{print "  symlinks under arch/scripts/tools: " $1}'

    if [[ -n "$TARGET_ARCH" ]]; then
        log "Arch check:"
        find "$OUTPUT_DIR/arch" -maxdepth 1 -mindepth 1 -printf "  %f\n" 2>/dev/null | sort || true
    fi
}

main "$@"
