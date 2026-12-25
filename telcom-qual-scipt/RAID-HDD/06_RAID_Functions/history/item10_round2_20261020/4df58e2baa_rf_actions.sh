#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== erase/patrol presence ==="
grep -icE "erase" /tmp/app.js; grep -icE "patrol" /tmp/app.js
grep -oE '/com/oembmc/[a-zA-Z0-9_/]*(rase|atrol|onsistency|nitialize)[a-zA-Z0-9_/]*' /tmp/app.js | sort -u
echo "=== CreateVirtualDrive payload ==="
grep -oE '.{80}action/CreateVirtualDrive.{500}' /tmp/app.js | head -c 1400
echo
echo "=== DeleteVirtualDrive payload ==="
grep -oE '.{200}action/DeleteVirtualDrive.{300}' /tmp/app.js | head -c 1000
echo
echo "=== StartStopLocate payload ==="
grep -oE '.{150}SetPhysicalManageStartStopLocate.{350}' /tmp/app.js | head -c 1200
echo
echo "=== HotSpare payload ==="
grep -oE '.{150}SetPhysicalManageHotSpare.{350}' /tmp/app.js | head -c 1100
rm -f /tmp/app.js
