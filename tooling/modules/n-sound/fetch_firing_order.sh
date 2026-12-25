#!/bin/sh
# Fetch Firing Order (https://github.com/Meenic/firing-order, MIT licence, by Meenic) at a pinned commit into DIR and
# verify it: firing-order.cpp (the whole program is this one file) and its LICENSE. N Sound's build bakes engines from it
# into bin/ndg_nsound_fo.bin (tooling/modules/n-sound/ndg_fo_bake.cpp); nothing of it runs on the car.
# Usage: fetch_firing_order.sh DIR   -> DIR/firing-order.cpp, DIR/LICENSE, DIR/COMMIT (the short commit id)
set -eu
C=${FIRING_ORDER_COMMIT:-a20d7eb944b2a4a8c9c8907ba3e3fb6cf9b37389}
SHA=${FIRING_ORDER_SHA256:-2e1e088485a8af7343bcbba1a83b161a20255299d319b789ab3016f758f7603c}       # of firing-order.cpp
LSHA=${FIRING_ORDER_LICENSE_SHA256:-d081be759a9544893ea05607d304c3831b3b3cd20509b1575733f3a9b9c45cad}
D=${1:?usage: fetch_firing_order.sh DIR}; mkdir -p "$D"
get(){   # file sha256
  if [ -f "$D/$1" ] && echo "$2  $D/$1" | sha256sum -c - >/dev/null 2>&1; then return 0; fi
  for n in 1 2 3; do
    if curl -fsSL --connect-timeout 20 --max-time 120 -o "$D/$1.part" "https://raw.githubusercontent.com/Meenic/firing-order/$C/$1" \
       && echo "$2  $D/$1.part" | sha256sum -c - >/dev/null 2>&1; then mv -f "$D/$1.part" "$D/$1"; return 0; fi
    echo "  try $n failed: $1" >&2; sleep $((n * 5))
  done
  rm -f "$D/$1.part"; return 1; }
get firing-order.cpp "$SHA" && get LICENSE "$LSHA" || { echo "could not fetch a verified Firing Order source ($C)" >&2; exit 1; }
echo "$C" | cut -c1-7 > "$D/COMMIT"
echo "firing-order $(cat "$D/COMMIT") source in $D (sha256 ok)"
