#!/bin/sh
# Build static x86_64 tooling/bin/ndg_web and run host self-test.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
OUT="$DIR/../../bin/ndg_web"
gcc -O2 -Wall -Wextra -static -s -o "$OUT" "$DIR/ndg_web.c"
ls -lh "$OUT"
"$OUT" --self-test
