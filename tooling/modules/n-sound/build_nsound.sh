#!/bin/bash
# Build bin/ndg_nsound (static x86-64) + AUDIT: the synth may only write to stdout / its status file / a WAV it is told to
# render; it must not open sockets, call ioctl or exec anything (no CAN, no D-Bus, no MICOM). Then bake the Firing Order
# engine tables (bin/ndg_nsound_fo.bin; needs g++ and curl) and run the host tests.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="$HERE/../../bin/ndg_nsound"
gcc -O2 -Wall -Wextra -Wno-misleading-indentation -static -o "$OUT" "$HERE/ndg_nsound.c" -lm
echo "built $OUT ($(stat -c %s "$OUT") bytes)"
echo "== AUDIT (no sockets / ioctl / exec) =="
T=$(mktemp -d); gcc -O2 -c -o "$T/n.o" "$HERE/ndg_nsound.c"
U=$(nm -u "$T/n.o" | awk '{print $2}' | tr '\n' ' '); echo "  external calls: $U"
BAD=$(nm -u "$T/n.o" | awk '{print $2}' | grep -E '^(socket|connect|bind|send|sendto|sendmsg|ioctl|exec.*|system|popen|fork|vfork|clone|ptrace|dlopen)$' || true)
rm -rf "$T"
[ -z "$BAD" ] && echo "  PASS: no socket/connect/send/ioctl/exec/fork/system/popen/dlopen" || { echo "  FAIL: $BAD"; exit 1; }
sha256sum "$OUT"
# the audio overlay switch (bin/AppTestAgent; the name is on micommanager's allowlist and unused on the car)
OA="$HERE/../../bin/AppTestAgent"
gcc -O2 -Wall -Wextra -Wno-misleading-indentation -static -o "$OA" "$HERE/ndg_audioch.c" && strip "$OA"
echo "built $OA ($(stat -c %s "$OA") bytes)"
echo "== AUDIT AppTestAgent (one MICOM method, AF_UNIX only, no exec) =="
T=$(mktemp -d); gcc -O2 -c -o "$T/a.o" "$HERE/ndg_audioch.c"
BAD=$(nm -u "$T/a.o" | awk '{print $2}' | grep -E '^(exec.*|system|popen|fork|vfork|clone|ptrace|dlopen|ioctl|sendto|sendmsg|bind)$' || true); rm -rf "$T"
[ -z "$BAD" ] && echo "  PASS: no exec/fork/system/popen/dlopen/ioctl/sendto/sendmsg/bind" || { echo "  FAIL: $BAD"; exit 1; }
[ "$(grep -c 'socket(' "$HERE/ndg_audioch.c")" = 1 ] && grep -q 'socket(AF_UNIX, SOCK_STREAM' "$HERE/ndg_audioch.c" && echo "  PASS: exactly one socket(): AF_UNIX (D-Bus system bus)" || { echo "  FAIL socket"; exit 1; }
M=$(grep -o 'send_call("[^"]*", "[^"]*", "[^"]*", "[^"]*"' "$HERE/ndg_audioch.c" | sort -u)
[ "$(echo "$M" | wc -l)" = 2 ] && echo "$M" | grep -q '"com.lge.car.micom", "/com/lge/car/micom", "com.lge.car.micom.audio", "SetAudioMixingCHChange"' && echo "$M" | grep -q '"Hello"' \
  && echo "  PASS: only Hello + com.lge.car.micom.audio.SetAudioMixingCHChange" || { echo "  FAIL: unexpected D-Bus call sites: $M"; exit 1; }
sha256sum "$OA"
# Firing Order engines (untested feature, profiles 101+): the pinned upstream source (MIT, Meenic/firing-order) is fetched
# and its engines are baked on this host into bin/ndg_nsound_fo.bin (ndg_fo_bake.cpp says why). The simulation itself never
# runs on the car. About 3 CPU-minutes; skipped when the table is newer than its sources (FO_REBAKE=1 forces it).
OB="$HERE/../../bin/ndg_nsound_fo.bin"
if [ "${FO_REBAKE:-0}" = 1 ] || [ ! -s "$OB" ] || [ "$HERE/ndg_fo_bake.cpp" -nt "$OB" ] || [ "$HERE/fetch_firing_order.sh" -nt "$OB" ]; then
  FO=$(mktemp -d); sh "$HERE/fetch_firing_order.sh" "$FO/src"
  g++ -O2 -std=c++17 -Wall -Wextra -I "$FO/src" -DFO_SOURCE="\"firing-order $(cat "$FO/src/COMMIT")\"" -o "$FO/ndg_fo_bake" "$HERE/ndg_fo_bake.cpp" -pthread
  "$FO/ndg_fo_bake" "$FO/fo.bin" && mv -f "$FO/fo.bin" "$OB"; rm -rf "$FO"
else echo "bin/ndg_nsound_fo.bin is up to date (FO_REBAKE=1 bakes it again)"; fi
echo "built $OB ($(stat -c %s "$OB") bytes)"; sha256sum "$OB"
bash "$HERE/test_nsound.sh"
