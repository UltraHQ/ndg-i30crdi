#!/bin/sh
# MENU-TITLE: Scan vehicle DTCs (UDS/OBD-II)
# MENU-DESC: Read fault codes from C-CAN (can1) ECUs via ISO-TP UDS 0x19 02
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN=""
for _b in "${NDG_CODE:-}/bin/ndg_diag" /tmp/.ndg_rt/bin/ndg_diag "${USB_ROOT:-}/bin/ndg_diag"; do
  [ -s "$_b" ] && { BIN="$_b"; break; }
done
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
OUT="/tmp/.ndg_diag.json"
if [ -z "$BIN" ]; then
  printf '{"ok":0,"action":"scan","iface":"can1","time":"","online":0,"total_ecus":10,"dtc_count":0,"error":"ndg_diag binary missing","ecus":[],"dtcs":[]}\n' > "$OUT"
  exit 1
fi
if [ ! -x "$STAGE" ] || [ "$BIN" -nt "$STAGE" ]; then
  mkdir -p /tmp/.ndg_diag_bin
  cp "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi
: > /tmp/.ndg_diag_busy
trap 'rm -f /tmp/.ndg_diag_busy' EXIT INT TERM
"$STAGE" scan can1 "$OUT"
