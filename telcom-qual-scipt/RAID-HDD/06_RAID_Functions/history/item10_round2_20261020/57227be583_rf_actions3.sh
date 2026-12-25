#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== ManageStartStopLocate ng-click ==="
grep -oE 'ng-click="[^"]*ManageStartStopLocate[^"]*"' /tmp/app.js | sort -u | head -6
echo "=== ManageHotSpare ng-click ==="
grep -oE 'ng-click="[^"]*ManageHotSpare[^"]*"' /tmp/app.js | sort -u | head -6
echo "=== setPhysicalDeviceState ng-click ==="
grep -oE 'ng-click="[^"]*etPhysicalDeviceState[^"]*"' /tmp/app.js | sort -u | head -6
echo "=== rebuild-related ng-click/functions ==="
grep -oE 'ng-click="[^"]*[Rr]ebuild[^"]*"' /tmp/app.js | sort -u | head -6
grep -oE '.{120}rebuild[A-Za-z]*=function.{200}' /tmp/app.js | head -c 900
echo
echo "=== delete VD ng-click ==="
grep -oE 'ng-click="[^"]*eleteVirtualDrive[^"]*"' /tmp/app.js | sort -u | head -4
echo "=== create VD array (raw around CreateVirtualDrive, wider) ==="
grep -oE '.{700}CreateVirtualDrive' /tmp/app.js | head -c 1500
rm -f /tmp/app.js
