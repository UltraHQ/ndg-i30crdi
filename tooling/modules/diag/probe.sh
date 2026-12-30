#!/bin/sh
# MENU-TITLE: Export UDS/OBD-II ECU probe to USB
# MENU-DESC: Dump supported 0x7E0 ECM & 48V BMS UDS DIDs to USB (uds_probe.txt)
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN=""
for _b in "${NDG_CODE:-}/bin/ndg_diag" /tmp/.ndg_rt/bin/ndg_diag "${USB_ROOT:-}/bin/ndg_diag"; do
  [ -s "$_b" ] && { BIN="$_b"; break; }
done
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
TMP="/tmp/.ndg_uds_probe.txt"
[ -n "$BIN" ] || exit 1
if [ ! -x "$STAGE" ] || [ "$BIN" -nt "$STAGE" ]; then
  mkdir -p /tmp/.ndg_diag_bin
  cp "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi
: > /tmp/.ndg_diag_busy
trap 'rm -f /tmp/.ndg_diag_busy' EXIT INT TERM
"$STAGE" probe all "$TMP"
{
  echo "# --- CAN interfaces ---"
  ip -details -statistics link show type can 2>/dev/null || ip link show 2>/dev/null | grep -i can || true
} >> "$TMP"
if [ -n "${USB_ROOT:-}" ] && [ -d "$USB_ROOT" ]; then
  cp "$TMP" "$USB_ROOT/uds_probe.txt" 2>/dev/null && sync
fi
