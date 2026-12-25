#!/bin/bash
# R123 entry point. No chassis power operation or host reboot is implemented.
set -eu
SCRIPT_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
exec python3 "$SCRIPT_DIR/nvme_link_reset_test.py" "$@"
