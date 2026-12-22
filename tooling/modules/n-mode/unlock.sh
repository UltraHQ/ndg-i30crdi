#!/bin/sh
# MENU-HIDE: 1   (N Mode hub page)
# MENU-TITLE: N Mode: unlock factory N Mode UI (RAM-only)
# MENU-DESC: Sets HighPerformanceCar in MICOM_STATUS_MESSAGE shared memory and reloads AppHomeScreen so the factory N Mode screens, gauges, G-force meter and timers load. RAM-only.
. "$(dirname "$0")/../_common.sh"
. "$(dirname "$0")/_nmode.sh"

sec "S0 check GUI & stage helper"
_gui=$(sed -n 's/^GUI=\([0-9]\).*/\1/p' /tmp/.ndg_car.conf 2>/dev/null | head -n 1)
if [ -n "$_gui" ] && [ "$_gui" != 1 ]; then
  echo "REFUSED: Factory N Mode QML exists only in NEW GUI (-gui:1); this car runs -gui:$_gui" >>"$L"
  sync; exit 2
fi
nmode_stage || { echo "REFUSED: bin/ndg_nmode_shm missing" >>"$L"; sync; exit 3; }

sec "S1 unlock MICOM_STATUS_MESSAGE HighPerformanceCar bit (RAM)"
"$NMB" unlock >>"$L" 2>&1 || { echo "REFUSED: could not unlock MICOM_STATUS_MESSAGE" >>"$L"; sync; exit 4; }

sec "S2 reload AppHomeScreen + AppOSDManager if needed"
_cur=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
_unl=$(cat "$NMPID" 2>/dev/null | head -n 1)
if [ -n "$_cur" ] && [ "$_cur" = "$_unl" ]; then
  echo "AppHomeScreen (pid $_cur) was already reloaded with N Mode unlocked" >>"$L"
else
  if nmode_reload_app AppHomeScreen; then
    pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1 > "$NMPID"
  fi
  [ -n "$(pidof AppOSDManager 2>/dev/null)" ] && nmode_reload_app AppOSDManager >/dev/null 2>&1 || true
fi
"$NMB" status >>"$L" 2>&1 || true
echo "RESULT: Factory N Mode unlocked in RAM (open All Menus -> N Mode, or use the shortcuts on NDG's N Mode page)" >>"$L"
sync; exit 0
