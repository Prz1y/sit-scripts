#!/bin/bash
set -euo pipefail
find /home/root/202511261 -type f -print0 | sort -z | xargs -0 sha256sum