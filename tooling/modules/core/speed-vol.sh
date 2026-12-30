#!/bin/sh
# RAM-only Speed-Dependent Real Hardware Volume Daemon supervisor (ndg_speedvol).
# Stages ndg_speedvol directly as /tmp/.ndg_svol_bin/AppEngineerMode (so /proc/<pid>/exe
# matches micommanager_userspace's allowlist natively for direct binary AF_UNIX D-Bus calls).
L="${L:-/dev/null}"
PIDF=/tmp/.ndg_speedvol.pid
BIN_DIR=/tmp/.ndg_svol_bin
STAGE="$BIN_DIR/AppEngineerMode"

find_bin() {
  for _b in "${NDG_CODE:-}/bin/ndg_speedvol" /tmp/.ndg_rt/bin/ndg_speedvol "${USB_ROOT:-}/bin/ndg_speedvol" /tmp/.ndg_code/bin/ndg_speedvol; do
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
    echo "speed-vol: ndg_speedvol binary not found" >>"$L"
    return 1
  }
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$_p" ] && [ -d "/proc/$_p" ] && cmp -s "$_bin" "$STAGE" 2>/dev/null; then
      echo "speed-vol: already running (pid $_p)" >>"$L"
      return 0
    fi
  fi
  kill_staged
  rm -f "$BIN_DIR/ndg_speedvol" "$STAGE" 2>/dev/null
  cp -f "$_bin" "$STAGE" 2>>"$L" && chmod 0755 "$STAGE" 2>>"$L"
  printf '0\n' > /tmp/.ndg_svol_quiet 2>/dev/null
  "$STAGE" >/tmp/.ndg_speedvol.err 2>&1 </dev/null &
  echo $! > "$PIDF"
  echo "speed-vol: ON (pid $!)" >>"$L"
}

do_off() {
  kill_staged
  rm -f /tmp/.ndg_svol_quiet
  printf '{"on":0,"mode":0,"spd":0,"base":0,"boost":0,"cur":0,"known":0,"paused":0}\n' > /tmp/.ndg_svol_status.json
  echo "speed-vol: OFF" >>"$L"
}

case "${1:-apply}" in
  on|1|2|3|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^SPEED_VOL=\([0-3]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-2}" != "0" ]; then do_on; else do_off; fi
    ;;
esac
