#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 40 curl -sk --compressed "$BMC/app.bundle.js" -o /tmp/app.js
echo "=== StateList construction ==="
grep -oE 'StateList[^=]{0,20}=\[[^\]]{0,500}\]' /tmp/app.js | head -c 1200
echo
echo "=== rebuild locale keys ==="
grep -oE '(rebuild|rebuilds)[a-zA-Z_]*:"[^"]{0,20}"' /tmp/app.js | sort -u | head -8
echo "=== online/offline locale ==="
grep -oE '(online|offline|goonline|rebuild):"[^"]{0,12}"' /tmp/app.js | sort -u | head -10
echo "=== create VD form defaults ==="
grep -oE 'VDName:"[^"]*",raidLevel:[^,]+,StripeSize:[^,]+,initState:[^,]+,diskPolicy:[^,]+,VDSize:[^,]+,readPolicy:[^,]+,writePolicy:[^,]+,accessPolicy:[^,]+,ioPolicy:[^,]+' /tmp/app.js | head -c 600
grep -oE '(raidLevel|StripeSize|initState|diskPolicy|readPolicy|writePolicy|accessPolicy|ioPolicy|VDSize):"[^"]*"' /tmp/app.js | sort -u | head -25
rm -f /tmp/app.js
