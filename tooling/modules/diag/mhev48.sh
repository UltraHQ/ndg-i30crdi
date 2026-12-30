#!/bin/sh
# MENU-TITLE: Fast 48V MHEV Starter-Generator (MHSG) live power poller
# MENU-DESC: Polls 48V BMS600PD voltage, current and kW at ~3 Hz while Motor dashboard is open
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

KEEP="/tmp/.ndg_mhev48.keep"
PIDF="/tmp/.ndg_mhev48.pid"
OUT="/tmp/.ndg_mhev48.json"
: > "$KEEP"

if [ -f "$PIDF" ]; then
  _p=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
    exit 0
  fi
fi

BIN=""
for _b in "${NDG_CODE:-}/bin/ndg_diag" /tmp/.ndg_rt/bin/ndg_diag "${USB_ROOT:-}/bin/ndg_diag"; do
  [ -s "$_b" ] && { BIN="$_b"; break; }
done
[ -n "$BIN" ] || exit 1

STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
if [ ! -x "$STAGE" ] || ! cmp -s "$BIN" "$STAGE" 2>/dev/null; then
  mkdir -p /tmp/.ndg_diag_bin
  cp -f "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi

"$STAGE" mhev48 can1 "$OUT" >/dev/null 2>&1 &
exit 0
