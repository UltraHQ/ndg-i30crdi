#!/bin/sh
# Build static x86_64 tooling/bin/ndg_speedvol and run host self-test.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
OUT="$DIR/../../bin/ndg_speedvol"
gcc -O2 -Wall -Wextra -static -s -o "$OUT" "$DIR/ndg_speedvol.c" -lm
ls -lh "$OUT"
"$OUT" --self-test
