#!/bin/bash
# Build bin/ndg_tap (static, x86-64): evdev touchscreen tap fallback for startup-confirm.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../../bin/ndg_tap"
gcc -O2 -Wall -Wextra -static -o "$OUT" "$HERE/ndg_tap.c"
echo "built $OUT ($(stat -c %s "$OUT") bytes)"
sha256sum "$OUT"
