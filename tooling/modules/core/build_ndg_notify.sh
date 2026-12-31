#!/bin/sh
# Build static x86_64 tooling/bin/ndg_notify and run host self-test.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
OUT="$DIR/../../bin/ndg_notify"
gcc -O2 -Wall -Wextra -static -s -o "$OUT" "$DIR/ndg_notify.c"
chmod +x "$OUT"
ls -lh "$OUT"
"$OUT" --self-test
