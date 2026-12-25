#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 20 curl -sk "$BMC/" 
echo "=== /login ==="
timeout 20 curl -sk "$BMC/login" | head -c 800
