#!/bin/sh
# MENU-TITLE: Live UDS/OBD-II sensors (DPF, EGT, 48V)
# MENU-DESC: Read live Euro-6d DPF, EGT, AdBlue, MAF and 48V BMS values over can1
# MENU-HIDE: 1
. "$(dirname "$0")/../_common.sh"

BIN="${NDG_CODE:-$USB_ROOT}/bin/ndg_diag"
OUT="/tmp/.ndg_diag_live.json"
if [ ! -x "$BIN" ]; then
  printf '{"ok":0,"iface":"can1","time":"","ecm_ok":0,"bms_ok":0}\n' > "$OUT"
  exit 1
fi
"$BIN" live can1 "$OUT"
