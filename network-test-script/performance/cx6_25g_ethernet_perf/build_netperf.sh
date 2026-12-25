#!/usr/bin/env bash
# Build official, unmodified netperf 2.7.0 variants for the CX6 adapter.
set -euo pipefail
source_archive=${1:?Usage: build_netperf.sh SOURCE_TAR_GZ INSTALL_ROOT}
install_root=${2:?Usage: build_netperf.sh SOURCE_TAR_GZ INSTALL_ROOT}
source_archive=$(readlink -f "$source_archive")
mkdir -p "$install_root"
install_root=$(readlink -f "$install_root")
expected=4569bafa4cca3d548eb96a486755af40bd9ceb6ab7c6abd81cc6aa4875007c4e
actual=$(sha256sum "$source_archive" | awk '{print $1}')
[[ "$actual" == "$expected" ]] || { echo "Unexpected source archive SHA256: $actual" >&2; exit 2; }
for variant in paced classic; do
    build_dir=$(mktemp -d "$install_root/build_${variant}_XXXXXXXX")
    tar -xzf "$source_archive" -C "$build_dir"
    cd "$build_dir/netperf-netperf-2.7.0"
    options=(--enable-intervals --enable-spin --enable-histogram --disable-dependency-tracking)
    [[ "$variant" == paced ]] || options+=(--disable-omni)
    CFLAGS='-O2 -fcommon' ./configure --prefix="$install_root/$variant" "${options[@]}" > "$build_dir/configure.log" 2>&1
    make -j"${BUILD_JOBS:-4}" > "$build_dir/make.log" 2>&1
    mkdir -p "$install_root/$variant/bin"
    install -m 755 src/netperf src/netserver "$install_root/$variant/bin/"
    "$install_root/$variant/bin/netperf" -V
    sha256sum "$install_root/$variant/bin/netperf" "$install_root/$variant/bin/netserver"
done
