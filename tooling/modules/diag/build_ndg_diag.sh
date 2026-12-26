#!/bin/sh
# Build static x86_64 tooling/bin/ndg_diag and run host self-test.
set -eu
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
OUT="$DIR/../../bin/ndg_diag"
gcc -O2 -Wall -Wextra -static -s -o "$OUT" "$DIR/ndg_diag.c"
ls -lh "$OUT"
"$OUT" --self-test
