#!/bin/bash
set -u
export LC_ALL=C
base=/root/rb_io_20261022
date -Is
dmesg > "$base/dmesg_before_R10rebuild.txt"
ipmitool sel elist > "$base/sel_before_R10rebuild.txt" 2>&1
echo "DMESG_LINES=$(wc -l < "$base/dmesg_before_R10rebuild.txt") SEL_LINES=$(wc -l < "$base/sel_before_R10rebuild.txt")"
