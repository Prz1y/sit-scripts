#!/bin/bash
set -euo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
VENV="$LOG_DIR/venv"
mkdir -p "$LOG_DIR"
if [[ ! -x "$VENV/bin/python3" ]]; then
    python3 -m venv --system-site-packages "$VENV"
fi
"$VENV/bin/python3" -m pip install --quiet --disable-pip-version-check --no-cache-dir \
    'Jinja2==3.1.6' 'tabulate==0.9.0' >/dev/null 2>&1
"$VENV/bin/python3" - <<'PY'
from importlib.metadata import version
import jinja2, tabulate, elftools
print('Jinja2=' + jinja2.__version__)
print('tabulate=' + tabulate.__version__)
print('pyelftools=' + elftools.__version__)
print('meson=' + version('meson'))
PY
