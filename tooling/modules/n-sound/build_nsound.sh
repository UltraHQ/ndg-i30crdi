#!/bin/bash
# Build bin/ndg_nsound (static x86-64) + AUDIT: the synth may only write to stdout / its status file / a WAV it is told to
# render; it must not open sockets, call ioctl or exec anything (no CAN, no D-Bus, no MICOM). Then bake the Firing Order
# engine tables (bin/ndg_nsound_fo.bin; needs g++ and curl) and run the host tests.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="$HERE/../../bin/ndg_nsound"
# Firing Order (MIT, Meenic/firing-order): the pinned upstream source, fetched, never in this repository. With it (and g++)
# ndg_nsound gets the simulation itself at 32 kHz and 24 kHz (ndg_fo_live.cpp, each rate in its own namespace) and the
# engine tables are baked below. Without it ndg_nsound still builds: its Firing Order engines then play the baked loops.
FO=$(mktemp -d); trap 'rm -rf "$FO"' EXIT; LIVE=""
if command -v g++ >/dev/null 2>&1 && sh "$HERE/fetch_firing_order.sh" "$FO/src"; then
  for r in 32 24; do
    sed "s/^constexpr double SR   = RATE \* 2.0;/constexpr double SR   = ${r}000.0;/" "$FO/src/firing-order.cpp" > "$FO/fo$r.cpp"
    [ "$(grep -c "^constexpr double SR   = ${r}000.0;" "$FO/fo$r.cpp")" = 1 ] || { echo "FAIL: the simulation rate line of firing-order.cpp has changed"; exit 1; }
    g++ -O2 -std=c++17 -Wall -Wextra -I "$FO" -DFO_TAG=$r -DFO_FILE="\"fo$r.cpp\"" -c -o "$FO/live$r.o" "$HERE/ndg_fo_live.cpp"
    LIVE="$LIVE $FO/live$r.o"
  done
  gcc -O2 -Wall -Wextra -Wno-misleading-indentation -DNS_FO_LIVE -c -o "$FO/n.o" "$HERE/ndg_nsound.c"
  g++ -static -o "$OUT" "$FO/n.o" $LIVE -lm
  cp -f "$FO/src/LICENSE" "$HERE/../../bin/ndg_nsound_fo.LICENSE.txt"     # goes on the stick next to the binary that contains it
else
  echo "NOTE: no g++ or no Firing Order source: ndg_nsound without the live simulation"
  gcc -O2 -Wall -Wextra -Wno-misleading-indentation -static -o "$OUT" "$HERE/ndg_nsound.c" -lm
fi
echo "built $OUT ($(stat -c %s "$OUT") bytes, $("$OUT" live || true))"
echo "== AUDIT (no sockets / ioctl / exec) =="
T=$(mktemp -d); gcc -O2 -DNS_FO_LIVE -c -o "$T/n.o" "$HERE/ndg_nsound.c"
U=$(nm -u "$T/n.o" | awk '{print $2}' | tr '\n' ' '); echo "  external calls: $U"
[ -z "$LIVE" ] || echo "  the simulation's: $(nm -u $LIVE | awk 'NF == 2 {print $2}' | grep -vE '^(_Z|__|_Unwind)' | sort -u | tr '\n' ' ')"
BAD=$(nm -u "$T/n.o" $LIVE | awk 'NF == 2 {print $2}' | grep -E '^(socket|connect|bind|send|sendto|sendmsg|ioctl|exec.*|system|popen|fork|vfork|clone|ptrace|dlopen)$' || true)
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
# Firing Order engines (untested feature, profiles 101+): their loops, recorded on this host into bin/ndg_nsound_fo.bin
# (ndg_fo_bake.cpp says how): what plays when the live simulation is switched off or too heavy for the head unit, and where
# ndg_nsound reads each engine's rev range, gears and level. About 3 CPU-minutes; skipped when the table is newer than its
# sources (FO_REBAKE=1 forces it).
OB="$HERE/../../bin/ndg_nsound_fo.bin"
if [ "${FO_REBAKE:-0}" = 1 ] || [ ! -s "$OB" ] || [ "$HERE/ndg_fo_bake.cpp" -nt "$OB" ] || [ "$HERE/fetch_firing_order.sh" -nt "$OB" ]; then
  sh "$HERE/fetch_firing_order.sh" "$FO/src"
  g++ -O2 -std=c++17 -Wall -Wextra -I "$FO/src" -DFO_SOURCE="\"firing-order $(cat "$FO/src/COMMIT")\"" -o "$FO/ndg_fo_bake" "$HERE/ndg_fo_bake.cpp" -pthread
  "$FO/ndg_fo_bake" "$FO/fo.bin" && mv -f "$FO/fo.bin" "$OB"
else echo "bin/ndg_nsound_fo.bin is up to date (FO_REBAKE=1 bakes it again)"; fi
echo "built $OB ($(stat -c %s "$OB") bytes)"; sha256sum "$OB"
SKIP_TESTS=${SKIP_TESTS:-0}; [ "$SKIP_TESTS" = 1 ] || bash "$HERE/test_nsound.sh"
