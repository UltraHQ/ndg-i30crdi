#!/bin/sh
# RAM-only 90 °C Optimal Engine Oil Temperature Top-OSD Notification supervisor (ndg_notify --oil-daemon).
L="${L:-/dev/null}"
PIDF=/tmp/.ndg_oil_notify.pid
BIN_DIR=/tmp/.ndg_oil_bin
STAGE="$BIN_DIR/ndg_notify"

find_bin() {
  for _b in "${NDG_CODE:-}/bin/ndg_notify" /tmp/.ndg_rt/bin/ndg_notify "${USB_ROOT:-}/bin/ndg_notify" /tmp/.ndg_code/bin/ndg_notify; do
    [ -s "$_b" ] && { echo "$_b"; return 0; }
  done
  return 1
}

kill_staged() {
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$_p" ] && kill "$_p" 2>/dev/null
    rm -f "$PIDF"
  fi
  for _d in /proc/[0-9]*; do
    _exe=$(readlink "$_d/exe" 2>/dev/null)
    case "$_exe" in
      "$BIN_DIR/"*) kill "${_d#/proc/}" 2>/dev/null ;;
    esac
  done
}

do_on() {
  mkdir -p "$BIN_DIR"
  _bin=$(find_bin) || {
    echo "oil-notify: ndg_notify binary not found" >>"$L"
    return 1
  }
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$_p" ] && [ -d "/proc/$_p" ] && cmp -s "$_bin" "$STAGE" 2>/dev/null; then
      echo "oil-notify: already running (pid $_p)" >>"$L"
      return 0
    fi
  fi
  kill_staged
  cp -f "$_bin" "$STAGE" 2>>"$L" && chmod 0755 "$STAGE" 2>>"$L"
  "$STAGE" --oil-daemon >/tmp/.ndg_oil_notify.err 2>&1 </dev/null &
  echo $! > "$PIDF"
  echo "oil-notify: ON (pid $!)" >>"$L"
}

do_off() {
  kill_staged
  printf '{"enabled":0,"state":"off"}\n' > /tmp/.ndg_oil_notify.json
  echo "oil-notify: OFF" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^OIL_WARM_NOTIFY=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
