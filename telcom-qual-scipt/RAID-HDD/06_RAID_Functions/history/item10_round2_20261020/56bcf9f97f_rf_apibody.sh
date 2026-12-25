#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
wc -c /tmp/app.js
echo "=== SetPhysicalDeviceState context ==="
grep -oE '.{300}SetPhysicalDeviceState.{200}' /tmp/app.js | head -c 1500
echo
echo "=== GetControllerConfig context ==="
grep -oE '.{200}GetControllerConfig.{300}' /tmp/app.js | head -c 1200
echo
echo "=== action request wrapper ==="
grep -oE 'raid/entry/action[^"]*"' /tmp/app.js | head -3
grep -oE '.{150}entry/action.{250}' /tmp/app.js | head -c 1200
rm -f /tmp/app.js
