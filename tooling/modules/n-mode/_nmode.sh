#!/bin/sh
# Shared helper for the RAM-only Factory N-Mode unlock (MICOM_STATUS_MESSAGE byte 0x21 bit 3 + AppHomeScreen reload).
# Writes only /tmp; /app and /rw_data are never modified. Ignition cycle without the stick = 100% factory.
NMD=/tmp/.ndg_nmode
NMB="$NMD/ndg_nmode_shm"
NMPID=/tmp/.ndg_nmode_ahs_pid

nmode_stage() {
  mkdir -p "$NMD"
  if [ ! -x "$NMB" ] && [ -f "$NDG_ROOT/bin/ndg_nmode_shm" ]; then
    cp "$NDG_ROOT/bin/ndg_nmode_shm" "$NMB" 2>/dev/null && chmod 0755 "$NMB"
  fi
  [ -x "$NMB" ]
}

# Restart a launcher-managed HMI app cleanly via com.lge.avn.applauncher (exact APPID from /proc/<pid>/environ; never guessed)
nmode_reload_app() {
  _app="$1"; _bin="/app/bin/$1"
  _ifc=com.lge.avn.applauncher.request
  _p=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
  [ -n "$_p" ] || { echo "n-mode: $_app not running yet (will read shm when AppLauncher starts it)" >>"$L"; return 0; }
  [ -n "$DBUS_SESSION_BUS_ADDRESS" ] || { echo "n-mode: WARN no session bus; cannot reload $_app" >>"$L"; return 1; }
  _id=$(tr '\0' '\n' < "/proc/$_p/environ" 2>/dev/null | sed -n 's/^APPID=\([0-9]*\)$/\1/p' | head -n 1)
  if [ -z "$_id" ]; then
    for _f in /log_data/AppLauncher.log /log_data/AppLauncher.log.1 /log_data/AppLauncher*.log; do
      [ -f "$_f" ] || continue
      _id=$(grep "Name : $_app" "$_f" 2>/dev/null | tail -n 1 | sed -n 's/.*AppID : \([0-9]*\),.*/\1/p')
      [ -n "$_id" ] && break
    done
  fi
  case "$_id" in ''|*[!0-9]*) echo "n-mode: WARN could not determine APPID for $_app (pid $_p) - skipping reload" >>"$L"; return 1;; esac
  echo "n-mode: reloading $_app (app id $_id, old pid $_p) via applauncher" >>"$L"
  run 6 dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request $_ifc.terminate int32:$_id
  _i=0; while [ $_i -lt 10 ] && [ -d "/proc/$_p" ]; do sleep 1; _i=$((_i+1)); done
  _np=""
  for _try in 1 2 3; do
    _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
    run 6 dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request $_ifc.launch int32:$_id string:"$_app" string:"$_bin"
    _j=0; while [ $_j -lt 8 ]; do sleep 1; _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1); { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break; _j=$((_j+1)); done
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
  done
  if [ -n "$_np" ] && [ "$_np" != "$_p" ]; then
    echo "n-mode: $_app back as pid $_np" >>"$L"
    return 0
  fi
  echo "n-mode: WARN $_app did not restart cleanly" >>"$L"
  return 1
}
