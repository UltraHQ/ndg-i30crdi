#!/bin/bash
# Build bin/ndg_audiometer (static x86-64) + strict audit (no sockets, ioctl, exec, dlopen).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../../bin/ndg_audiometer"
gcc -O2 -Wall -Wextra -static -o "$OUT" "$HERE/ndg_audiometer.c" -lm && strip "$OUT"
echo "built $OUT ($(stat -c %s "$OUT") bytes)"
T=$(mktemp -d); gcc -O2 -c -o "$T/m.o" "$HERE/ndg_audiometer.c"
BAD=$(nm -u "$T/m.o" | awk '{print $2}' | grep -E '^(socket|connect|bind|send|sendto|sendmsg|ioctl|exec.*|system|popen|fork|vfork|clone|ptrace|dlopen)$' || true)
rm -rf "$T"
[ -z "$BAD" ] && echo "  PASS: no socket/connect/send/ioctl/exec/fork/system/popen/dlopen" || { echo "  FAIL: $BAD"; exit 1; }
sha256sum "$OUT"
