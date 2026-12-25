#!/bin/bash
set -u
if command -v ipmitool >/dev/null 2>&1; then
  command -v ipmitool
  ipmitool lan print 1 2>&1
else
  printf '%s\n' 'ipmitool not installed'
fi