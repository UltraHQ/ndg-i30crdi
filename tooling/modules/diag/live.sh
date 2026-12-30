#!/bin/sh
# MENU-TITLE: Live UDS/OBD-II sensors (DPF, EGT, 48V)
# MENU-DESC: Read live Euro-6d DPF, EGT, AdBlue, MAF and 48V BMS values over can1
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN=""
for _b in "${NDG_CODE:-}/bin/ndg_diag" /tmp/.ndg_rt/bin/ndg_diag "${USB_ROOT:-}/bin/ndg_diag"; do
  [ -s "$_b" ] && { BIN="$_b"; break; }
done
STAGE="/tmp/.ndg_diag_bin/AppTestAgent"
OUT="/tmp/.ndg_diag_live.json"
if [ -z "$BIN" ]; then
  printf '{"ok":0,"iface":"can1","time":"","ecm_ok":0,"bms_ok":0}\n' > "$OUT"
  exit 1
fi
if [ ! -x "$STAGE" ] || ! cmp -s "$BIN" "$STAGE" 2>/dev/null; then
  mkdir -p /tmp/.ndg_diag_bin
  cp -f "$BIN" "$STAGE" && chmod 0755 "$STAGE"
fi
: > /tmp/.ndg_diag_busy
trap 'rm -f /tmp/.ndg_diag_busy' EXIT INT TERM
"$STAGE" live can1 "$OUT"
