#!/bin/sh
# MENU-HIDE: 1   (payload.sh, at plug)
# CarPlay media audio shim, mounted at plug BEFORE AppProjection first starts, so it loads with the shim and no restart is
# needed (the way addioCable's boot unit does it, but RAM-only: a bind mount on tmpfs, gone at the next reboot).
# payload.sh runs this right after the start-up notice step (~8.6 s uptime) when CP_WIRELESS_AUTO=1 and CP_AUDIO_SHIM=1;
# AppProjection starts at ~8-13 s (plug logs 2026-12-16/17). Too late (AppProjection already up) = nothing done here: the
# CarPlay worker restarts it once, before wireless AA loads its helper (with TRY_UNTESTED=1 on a fresh boot: restarted
# here, at once; see below). Fail-closed on any unknown framework.
. "$(dirname "$0")/_cpaac.sh"
L=${L:-/dev/null}
BIN=${BIN:-$(dirname "$0")/../../bin}
up(){ cut -d' ' -f1 /proc/uptime 2>/dev/null; }
[ -f "$BIN/libcpaac.so" ] || { echo "audio shim premount: libcpaac.so not in this build" >>"$L"; exit 0; }
_p=$(ap_pid)
if [ -n "$_p" ]; then
  # Lost the race (on-car 2026-12-27: AppProjection started at ~9 s, this ran at ~10 s). The worker's restart then came at
  # ~49 s and wireless Android Auto, ready at ~28 s, waited for it until ~60 s. Untested, so only with TRY_UNTESTED=1:
  # on a fresh boot (uptime under CP_PREMOUNT_RESTART_UP, 30 s) bind now and restart AppProjection now, while the copy to
  # RAM and the hub start-up run and nothing uses it yet. The worker later finds the shim loaded and restarts nothing; if
  # it is not, the worker does what it always did. Never with an Apple device on USB or an Android Auto helper loaded.
  _u=$(up); _ui=${_u%%.*}
  if [ "$(cp_sv TRY_UNTESTED)" = 1 ] && [ "${_ui:-999}" -lt "${CP_PREMOUNT_RESTART_UP:-30}" ] 2>/dev/null && ! fw_bound && ! apple_on_usb && \
     ! grep -q ndg_aa_native.so "/proc/$_p/maps" 2>/dev/null && cpaac_fw_known "$(sha256sum "$FW" 2>/dev/null | cut -c1-64)"; then
    mkdir -p /run/iap2bt
    if cp_stage_bind; then
      echo "audio shim premount: AppProjection already running (pid $_p, uptime $_u) - bound, restarting it now instead of later (untested: TRY_UNTESTED=1)" >>"$L"
      ( _np=$(restart_ap); echo "audio shim premount: AppProjection restarted early: pid ${_np:-NONE within 30 s - the worker checks again} at uptime $(up)" >>"$L" ) </dev/null >/dev/null 2>&1 &
    fi
    exit 0
  fi
  echo "audio shim premount: AppProjection already running (pid $_p, uptime $_u) - the CarPlay worker restarts it once" >>"$L"; exit 0
fi
fw_bound && { echo "audio shim premount: $FW already bound (an earlier plug in this boot)" >>"$L"; exit 0; }
_s=$(sha256sum "$FW" 2>/dev/null | cut -c1-64)
cpaac_fw_known "$_s" || { echo "audio shim premount: SKIPPED (fail-closed): $FW sha256 ${_s:-missing} is not the framework the shim knows" >>"$L"; exit 0; }
mkdir -p /run/iap2bt
if cp_stage_bind; then
  _p=$(ap_pid)
  echo "audio shim premount: bound over $FW at uptime $(up)$([ -n "$_p" ] && echo " - but AppProjection (pid $_p) started meanwhile: the worker checks and restarts it if it has no shim")" >>"$L"
fi
exit 0
