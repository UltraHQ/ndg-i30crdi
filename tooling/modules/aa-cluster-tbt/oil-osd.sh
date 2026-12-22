#!/bin/sh
# MENU-HIDE: 1   (called by follow.sh when oil hits target °C, and by oil-warm-test.sh)
# Triggers:
#   1) /tmp/.ndg_oil_warm_banner (feeds NdgHub.qml + AppOSDManager osdAlert.qml overlay)
#   2) Native AppOSDManager NotifyOSDRequest (shows top-of-screen bar OVER fullscreen Android Auto for 5 s, no click)
#   3) Audible 1 s chime via ALSA (aplay + ndg_nsound tone) when OIL_WARM_BEEP=1 (no MICOM allowlist needed!)
set +e
L=${NDG_LOG:-/dev/null}
DEG="${1:-90}"
NOW=$(date +%s 2>/dev/null || echo 1)
printf '%s|%s\n' "$NOW" "$DEG" > /tmp/.ndg_oil_warm_banner 2>/dev/null

# 1. Native AppOSDManager top-bar OSD over EVERY app (including fullscreen Android Auto)
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  [ -f /tmp/session_appmgr.env ] && . /tmp/session_appmgr.env 2>/dev/null
  if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    _op=$(pidof AppOSDManager 2>/dev/null | cut -d' ' -f1)
    [ -n "$_op" ] && DBUS_SESSION_BUS_ADDRESS=$(tr '\0' '\n' < "/proc/$_op/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
  fi
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && export DBUS_SESSION_BUS_ADDRESS
fi
if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-send >/dev/null 2>&1; then
  # 44-byte cmds header (11 x int32 LE):
  # type=1 (osdAlert), display=0, spec=0, show=1, timeout=5000 (0x1388), appId=1, event=0, info=0, priority=0, 0, 0
  dbus-send --session --type=method_call \
    --dest=com.lge.hkmc.avn.appfunc.AppOSDManager \
    /com/lge/hkmc/avn/appfunc/appInterface \
    com.lge.hkmc.avn.appfunc.appInterface.NotifyOSDRequest \
    array:byte:0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x88,0x13,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00 \
    >/dev/null 2>&1
  echo "oil-osd: NotifyOSDRequest sent (${DEG} C)" >>"$L"
fi

# 2. Audible chime via ALSA (when OIL_WARM_BEEP=1): bypasses micommanager SetBeepPlay allowlist!
if grep -q '^OIL_WARM_BEEP=1' /tmp/.ndg_settings.conf 2>/dev/null && command -v aplay >/dev/null 2>&1; then
  NSBIN=""
  for _c in /tmp/.ndg_nsound_bin/ndg_nsound /tmp/.ndg_rt/bin/ndg_nsound "$(dirname "$0")/../../bin/ndg_nsound"; do
    [ -x "$_c" ] && { NSBIN="$_c"; break; }
  done
  if [ -n "$NSBIN" ]; then
    ( "$NSBIN" tone 1 2>/dev/null | aplay -q -D main_mixer -t raw -f S16_LE -r 48000 -c 2 2>/dev/null || \
      "$NSBIN" tone 1 2>/dev/null | aplay -q -D noti_mixer -t raw -f S16_LE -r 48000 -c 2 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    echo "oil-osd: ALSA chime played via $NSBIN" >>"$L"
  fi
fi
exit 0
