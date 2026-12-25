#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/diskfw_vendor_package_20261013_1523
mkdir -p "$base/bin"
extract_binary() {
 local rpmfile=$1 pattern=$2 output=$3 member
 rpm -qpl "$rpmfile" > "$output.rpm_file_list.txt"
 rpm2cpio "$rpmfile" > "$output.archive.cpio"
 cpio -it < "$output.archive.cpio" 2>/dev/null > "$output.cpio_file_list.txt"
 member=$(grep -E "/$pattern$" "$output.cpio_file_list.txt" | grep -Ev '/share/|/doc/|/licenses/')
 [[ $(printf '%s\n' "$member" | wc -l) == 1 ]]
 cpio -i --to-stdout "$member" < "$output.archive.cpio" 2>/dev/null > "$output"
 chmod 0755 "$output"
 file "$output"
 sha256sum "$output"
}
extract_binary "$base/hdparm-9.54-4.el8.x86_64.rpm" hdparm "$base/bin/hdparm954"
extract_binary "$base/Arcconf-4.07-25335.x86_64.rpm" arcconf "$base/bin/arcconf"
extract_binary "$base/storcli-007.2105.0000.0000-1.noarch.rpm" storcli64 "$base/bin/storcli64"
set +e
printf '\nVENDOR_HDPARM_VERSION\n'; "$base/bin/hdparm954" -V
printf '\nSTORCLI_CONTROLLER_DETECTION\n'; "$base/bin/storcli64" show
printf 'STORCLI_DETECTION_EXIT=%s\n' "$?"
printf '\nARCCONF_CONTROLLER_DETECTION\n'; "$base/bin/arcconf" LIST
printf 'ARCCONF_DETECTION_EXIT=%s\n' "$?"
printf '\nSYSTEM_HDPARM_VERSION\n'; /usr/sbin/hdparm -V
