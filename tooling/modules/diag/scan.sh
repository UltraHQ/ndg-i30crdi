#!/bin/sh
# MENU-TITLE: Scan vehicle DTCs (UDS/OBD-II)
# MENU-DESC: Read fault codes from C-CAN (can1) ECUs via ISO-TP UDS 0x19 02
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN="${NDG_CODE:-$USB_ROOT}/bin/ndg_diag"
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
OUT="/tmp/.ndg_diag.json"
if [ ! -x "$BIN" ]; then
  printf '{"ok":0,"action":"scan","iface":"can1","time":"","online":0,"total_ecus":10,"dtc_count":0,"error":"ndg_diag binary missing","ecus":[],"dtcs":[]}\n' > "$OUT"
  exit 1
fi
if [ ! -x "$STAGE" ] || [ "$BIN" -nt "$STAGE" ]; then
  mkdir -p /tmp/.ndg_diag_bin
  cp "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi
"$STAGE" scan can1 "$OUT"
