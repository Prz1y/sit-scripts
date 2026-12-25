#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== StateList / physicalStateList construction ==="
grep -oE '.{80}StateListCopy.{200}' /tmp/app.js | head -c 1400
echo
grep -oE '.{100}physicalStateList.{200}' /tmp/app.js | head -c 900
echo
echo "=== Offline/Online state values ==="
grep -oE '\{text:[^}]*state:[^}]*\}' /tmp/app.js | head -8
grep -oE 'state:"[A-Za-z_]+"' /tmp/app.js | sort -u | head -10
grep -oE 'state:[0-9]+' /tmp/app.js | sort -u | head -10
rm -f /tmp/app.js
