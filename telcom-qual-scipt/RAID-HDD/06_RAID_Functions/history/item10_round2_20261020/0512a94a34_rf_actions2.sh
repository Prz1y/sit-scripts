#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== CreateVirtualDrive array construction ==="
grep -oE 'y=\[[^\]]{0,400}\];a\.postApiFunction\("/com/oembmc/controller/raid/entry/action/CreateVirtualDrive' /tmp/app.js | head -c 800
echo
echo "=== locate call site ==="
grep -oE '.{350}SetPhysicalManageStartStopLocate' /tmp/app.js | head -c 900
echo
echo "=== hotspare call site ==="
grep -oE '.{350}SetPhysicalManageHotSpare' /tmp/app.js | head -c 900
echo
echo "=== erase contexts ==="
grep -oE '.{100}[Ee]rase.{150}' /tmp/app.js | head -c 1000
echo
echo "=== patrol contexts ==="
grep -oE '.{100}[Pp]atrol.{150}' /tmp/app.js | head -c 800
rm -f /tmp/app.js
