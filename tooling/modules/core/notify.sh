#!/bin/sh
# MENU-TITLE: Test-Popup senden (90 °C Öltemp)
# MENU-DESC: Sendet ein natives Top-OSD Material-Popup an AppOSDManager (API + Demo)
# MENU-HIDE: 1
#
# Reusable NDG Top-OSD Pop-Up Notification API (AppOSDManager NotifyOSDRequest):
#   sh notify.sh "<message>" ["<tag>"] [info|ok|oil|warn|alert] [duration_ms]
# When invoked with no arguments (e.g. via NDG tap runner core.notify), sends a live 90 °C Oil Temp preview toast.
L="${L:-/dev/null}"

find_bin() {
  for _b in "${NDG_CODE:-}/bin/ndg_notify" /tmp/.ndg_oil_bin/ndg_notify /tmp/.ndg_rt/bin/ndg_notify "${USB_ROOT:-}/bin/ndg_notify" /tmp/.ndg_code/bin/ndg_notify; do
    [ -x "$_b" ] && { echo "$_b"; return 0; }
  done
  return 1
}

BIN=$(find_bin) || {
  echo "notify: ndg_notify binary not found" >>"$L"
  echo "ndg_notify fehlt"
  exit 1
}

if [ $# -eq 0 ]; then
  _oil=$(sed -n 's/.*"OIL_C":\([-0-9.]*\).*/\1/p' /tmp/.ndg_can.json 2>/dev/null | head -n 1)
  if [ -n "$_oil" ]; then
    _oil_int=$(printf '%.0f' "$_oil" 2>/dev/null || echo "90")
    _msg="Optimale Öltemperatur erreicht (aktuell ${_oil_int} °C) — Motor warm"
  else
    _msg="Optimale Öltemperatur erreicht (90 °C) — Motor warm"
  fi
  "$BIN" "$_msg" --tag "MOTOR · 90 °C" --style oil --ms 5000 >>"$L" 2>&1 && echo "Top-Popup gesendet" || echo "Popup fehlgeschlagen"
  exit 0
fi

MSG="$1"
TAG="${2:-}"
STYLE="${3:-info}"
MS="${4:-4500}"

if [ -n "$TAG" ]; then
  exec "$BIN" "$MSG" --tag "$TAG" --style "$STYLE" --ms "$MS"
else
  exec "$BIN" "$MSG" --style "$STYLE" --ms "$MS"
fi
