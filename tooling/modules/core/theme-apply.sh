#!/bin/sh
# MENU-HIDE: 1   (called by settings-apply.sh and payload.sh when HU_THEME=1 or 2)
# RAM-only Head Unit Day/Light vs Night/Dark theme switcher via factory NotifyThemeStatusChanged signal.
# HU_THEME: 0 = Factory (do nothing), 1 = Dark (Night, int32:0), 2 = Light (Day, int32:1).
set +e
L=${NDG_LOG:-/dev/null}
MODE=${1:-$(sed -n 's/^HU_THEME=\([0-9]*\).*/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | head -n 1)}
case "$MODE" in
  1) VAL=0; NAME="Dark (Night)"; rm -f /tmp/GUI_THEME_DAY; : > /tmp/GUI_THEME_NIGHT ;;
  2) VAL=1; NAME="Light (Day)";  rm -f /tmp/GUI_THEME_NIGHT; : > /tmp/GUI_THEME_DAY ;;
  *) echo "hu-theme: HU_THEME=${MODE:-0} (factory, unchanged)" >>"$L"; exit 0 ;;
esac

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  [ -f /tmp/session_appmgr.env ] && . /tmp/session_appmgr.env 2>/dev/null
  if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    _p=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
    [ -n "$_p" ] && DBUS_SESSION_BUS_ADDRESS=$(tr '\0' '\n' < "/proc/$_p/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
  fi
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && export DBUS_SESSION_BUS_ADDRESS
fi

if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-send >/dev/null 2>&1; then
  dbus-send --session --type=signal /com/lge/hkmc/avn/appfunc/appInterface \
    com.lge.hkmc.avn.appfunc.appInterface.NotifyThemeStatusChanged int32:"$VAL" >/dev/null 2>&1
  echo "hu-theme: applied $NAME (NotifyThemeStatusChanged int32:$VAL)" >>"$L"
else
  echo "hu-theme: marker set for $NAME, but session bus not ready yet" >>"$L"
fi
exit 0
