# shellcheck shell=bash
avl_kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
export PATH="$avl_kit/bin:$PATH"
unset avl_kit
