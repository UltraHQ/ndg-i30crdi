#!/bin/sh
# MENU-TITLE: Clear vehicle DTCs (UDS/OBD-II)
# MENU-DESC: Clear fault codes on C-CAN (can1) ECUs at standstill (SPD <= 1 km/h)
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN=""
for _b in "${NDG_CODE:-}/bin/ndg_diag" /tmp/.ndg_rt/bin/ndg_diag "${USB_ROOT:-}/bin/ndg_diag"; do
  [ -s "$_b" ] && { BIN="$_b"; break; }
done
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
OUT="/tmp/.ndg_diag.json"
if [ -z "$BIN" ]; then
  printf '{"ok":0,"action":"clear","iface":"can1","time":"","online":0,"total_ecus":10,"dtc_count":0,"error":"ndg_diag binary missing","ecus":[],"dtcs":[]}\n' > "$OUT"
  exit 1
fi
if [ ! -x "$STAGE" ] || [ "$BIN" -nt "$STAGE" ]; then
  mkdir -p /tmp/.ndg_diag_bin
  cp "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi

# Safety guard: refuse to clear DTCs while moving (check live speed from ndg_fast.json)
_spd=$(sed -n 's/.*"spd":\([0-9]*\).*/\1/p' /tmp/.ndg_fast.json 2>/dev/null | head -n 1)
if [ -n "$_spd" ] && [ "$_spd" -gt 1 ]; then
  printf '{"ok":0,"action":"clear","iface":"can1","time":"","online":0,"total_ecus":10,"dtc_count":0,"error":"Loeschen nur im Stand erlaubt (SPD %s km/h)","ecus":[],"dtcs":[]}\n' "$_spd" > "$OUT"
  exit 1
fi

: > /tmp/.ndg_diag_busy
trap 'rm -f /tmp/.ndg_diag_busy' EXIT INT TERM
"$STAGE" clear can1 "$OUT" all
