#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
source /etc/os-release
if [[ $ID != ubuntu || $VERSION_ID != 22.04 || $(uname -r) != 5.15.0-25-generic ]]; then
    printf "Expected Ubuntu 22.04 with 5.15.0-25-generic, got %s / %s\n" "$PRETTY_NAME" "$(uname -r)" >&2
    exit 2
fi
[[ $(dpkg --print-architecture) == amd64 ]] || { echo "Expected amd64 Ubuntu packages" >&2; exit 2; }
sha256sum --check --quiet --strict SHA256SUMS
echo 'Deployment payload checksums match.'

mkdir -p tool-root bin
for package in packages/*.deb; do
    dpkg-deb --field "$package" Package Version Architecture
    dpkg-deb --extract "$package" tool-root
done

for tool in lat_mem_rd memtester stressapptest numactl; do
    mapfile -t paths < <(find tool-root -type f -name "$tool" -executable)
    if (( ${#paths[@]} != 1 )); then
        printf 'Expected one executable for %s, found %d\n' "$tool" "${#paths[@]}" >&2
        exit 2
    fi
    ln -sfn -- "../${paths[0]}" "bin/$tool"
done

for tool in bin/lat_mem_rd bin/memtester bin/stressapptest bin/numactl hygon-stream/opencc/opencc-multi-640373721; do
    deps=$(LD_LIBRARY_PATH="$PWD/hygon-stream/lib" ldd "$tool")
    printf '\n%s\n%s\n' "$tool" "$deps"
    if grep -q 'not found' <<< "$deps"; then
        exit 2
    fi
done
bin/numactl --hardware
bin/run-avl-stream --show-placement
