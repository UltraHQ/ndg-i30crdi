#!/bin/sh
# Build bin/ndg_nmode_shm (static x86-64, no glibc version coupling on the head unit).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../../bin/ndg_nmode_shm"
mkdir -p "$HERE/../../bin"
gcc -O2 -Wall -Wextra -static -o "$OUT" "$HERE/ndg_nmode_shm.c"
chmod 0755 "$OUT"
echo "built $OUT ($(stat -c %s "$OUT") bytes) sha256 $(sha256sum "$OUT" | cut -c1-64)"
