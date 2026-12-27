#!/bin/sh
# MENU-TITLE: Export UDS/OBD-II ECU probe to USB
# MENU-DESC: Dump supported 0x7E0 ECM & 48V BMS UDS DIDs to USB (uds_probe.txt)
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN="${NDG_CODE:-$USB_ROOT}/bin/ndg_diag"
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
TMP="/tmp/.ndg_uds_probe.txt"
[ -x "$BIN" ] || exit 1
if [ ! -x "$STAGE" ] || [ "$BIN" -nt "$STAGE" ]; then
  mkdir -p /tmp/.ndg_diag_bin
  cp "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi
"$STAGE" probe all "$TMP"
{
  echo "# --- CAN interfaces ---"
  ip -details -statistics link show type can 2>/dev/null || ip link show 2>/dev/null | grep -i can || true
} >> "$TMP"
if [ -n "${USB_ROOT:-}" ] && [ -d "$USB_ROOT" ]; then
  cp "$TMP" "$USB_ROOT/uds_probe.txt" 2>/dev/null && sync
fi
