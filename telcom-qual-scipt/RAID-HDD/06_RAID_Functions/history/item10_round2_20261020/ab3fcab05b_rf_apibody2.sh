#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== setPhysicalDeviceState call sites ==="
grep -oE '.{260}setPhysicalDeviceState\(.{80}' /tmp/app.js | grep -v "function(e,t)" | head -c 1800
echo
echo "=== postApiFunction definition ==="
grep -oE 'postApiFunction[=:]function.{450}' /tmp/app.js | head -c 1200
echo
echo "=== offline menu value ==="
grep -oE '.{160}(OFFLINE|offlineVal|stateVal).{160}' /tmp/app.js | head -c 1000
rm -f /tmp/app.js
