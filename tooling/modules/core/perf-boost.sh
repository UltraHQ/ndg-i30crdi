#!/bin/sh
# RAM-only Performance Boost v2 for Gen5W (100% watchdog-safe & Bluelink-safe; never kills processes or modifies /app).
# - Wayland compositor (weston) -> nice -8 for tear-free 60 FPS UI & Android Auto
# - UI & Android Auto (AppHomeScreen, AppProjection) -> nice -5
# - CPU scaling_governor -> schedutil / ondemand / performance (if previously powersave/conservative)
# - Unused / background bloat (CarPlay iAP2/mdnsd, offline AppSDS 16.8 MB, AppVH, MOFManager, DLT, scanners) -> nice +19 & idle I/O
# - VM cache tuned (vfs_cache_pressure=50, swappiness=10)
ORIG=/tmp/.ndg_perf_orig
L="${L:-/dev/null}"

TOP_PROCS="weston"
HI_PROCS="AppHomeScreen AppProjection AppOSDManager AppSetup AppMediaPlayer AppRadio BluetoothHMI AppNavi AppStatusBar"
LO_PROCS="dlt-daemon dlt-system dlt-receive TmsVcrmApp AppSDS AppVH MediaBrowser lightmediascanner carplay_iAP2 carplay_mdnsd iAP2Service-2.0 mdnsd MOFManager NaviUpdateApp AppUpgrade AppDMClient AppScomoDM AppLogExtractor AppAutoKey neard auditd"

has_ionice() { command -v ionice >/dev/null 2>&1; }

set_nice() {
  _lv="$1"; shift
  for _n in "$@"; do
    for _p in $(pidof "$_n" 2>/dev/null); do
      renice -n "$_lv" -p "$_p" >/dev/null 2>&1 || renice "$_lv" "$_p" >/dev/null 2>&1
      if [ "$_lv" -ge 15 ] && has_ionice; then
        ionice -c 3 -p "$_p" >/dev/null 2>&1
      elif [ "$_lv" -le 0 ] && has_ionice; then
        ionice -c 0 -p "$_p" >/dev/null 2>&1
      fi
    done
  done
}

apply_once() {
  set_nice -10 $TOP_PROCS
  set_nice -5 $HI_PROCS
  set_nice 19 $LO_PROCS

  _g0=/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
  _ga=/sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors
  _gt_min=/sys/class/drm/card0/gt_min_freq_mhz
  _gt_max=/sys/class/drm/card0/gt_max_freq_mhz
  _gt_bst=/sys/class/drm/card0/gt_boost_freq_mhz
  _gt_rp1=/sys/class/drm/card0/gt_RP1_freq_mhz
  _ps_min=/sys/devices/system/cpu/intel_pstate/min_perf_pct
  if [ ! -f "$ORIG" ]; then
    _cp=$(cat /proc/sys/vm/vfs_cache_pressure 2>/dev/null || echo "")
    _sw=$(cat /proc/sys/vm/swappiness 2>/dev/null || echo "")
    _gv=$(cat "$_g0" 2>/dev/null || echo "")
    _gm=$(cat "$_gt_min" 2>/dev/null || echo "")
    _gb=$(cat "$_gt_bst" 2>/dev/null || echo "")
    _pm=$(cat "$_ps_min" 2>/dev/null || echo "")
    printf 'CP=%s\nSW=%s\nGOV=%s\nGTMIN=%s\nGTBST=%s\nPSMIN=%s\n' "$_cp" "$_sw" "$_gv" "$_gm" "$_gb" "$_pm" > "$ORIG"
  fi
  [ -w /proc/sys/vm/vfs_cache_pressure ] && echo 50 > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
  [ -w /proc/sys/vm/swappiness ] && echo 10 > /proc/sys/vm/swappiness 2>/dev/null

  # Keep Intel Apollo Lake Gen9 GPU warm (eliminates 100->650 MHz wake stutter on first swipe/animation frames)
  if [ -r "$_gt_max" ]; then
    _gmax=$(cat "$_gt_max" 2>/dev/null)
    _grp1=$(cat "$_gt_rp1" 2>/dev/null)
    case "$_gmax" in ''|*[!0-9]*) _gmax=0 ;; esac
    case "$_grp1" in ''|*[!0-9]*) _grp1=400 ;; esac
    if [ "$_gmax" -ge 300 ]; then
      [ -w "$_gt_bst" ] && echo "$_gmax" > "$_gt_bst" 2>/dev/null
      _gwant=400
      [ "$_grp1" -gt 250 ] && [ "$_grp1" -lt "$_gwant" ] && _gwant="$_grp1"
      [ "$_gwant" -gt "$_gmax" ] && _gwant="$_gmax"
      [ -w "$_gt_min" ] && echo "$_gwant" > "$_gt_min" 2>/dev/null
    fi
  fi

  if [ -w "$_ps_min" ]; then
    _curp=$(cat "$_ps_min" 2>/dev/null)
    case "$_curp" in ''|*[!0-9]*) _curp=100 ;; esac
    [ "$_curp" -lt 35 ] && echo 35 > "$_ps_min" 2>/dev/null
  fi

  if [ -r "$_ga" ] && [ -r "$_g0" ]; then
    _cur=$(cat "$_g0" 2>/dev/null)
    if [ "$_cur" = "powersave" ] || [ "$_cur" = "conservative" ]; then
      _avail=$(cat "$_ga" 2>/dev/null)
      _pick=""
      for _cand in schedutil ondemand performance; do
        case " $_avail " in *" $_cand "*) _pick="$_cand"; break ;; esac
      done
      if [ -n "$_pick" ]; then
        for _gf in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
          [ -w "$_gf" ] && echo "$_pick" > "$_gf" 2>/dev/null
        done
      fi
    fi
  fi
}

do_on() {
  apply_once
  # Delayed pass after 25 s to catch late-booting AppSDS / TmsVcrmApp / AppProjection / MOFManager
  ( sleep 25; apply_once ) >/dev/null 2>&1 </dev/null &
  echo "perf-boost: ON (weston -10, UI/AA -5, Intel Gen9 GPU warm, bloat +19/idle-IO, governor+VM tuned)" >>"$L"
}

do_off() {
  set_nice 0 $TOP_PROCS $HI_PROCS $LO_PROCS
  if [ -f "$ORIG" ]; then
    _cp=$(sed -n 's/^CP=\([0-9]*\)$/\1/p' "$ORIG")
    _sw=$(sed -n 's/^SW=\([0-9]*\)$/\1/p' "$ORIG")
    _gv=$(sed -n 's/^GOV=\([A-Za-z0-9_-]*\)$/\1/p' "$ORIG")
    _gm=$(sed -n 's/^GTMIN=\([0-9]*\)$/\1/p' "$ORIG")
    _gb=$(sed -n 's/^GTBST=\([0-9]*\)$/\1/p' "$ORIG")
    _pm=$(sed -n 's/^PSMIN=\([0-9]*\)$/\1/p' "$ORIG")
    [ -n "$_cp" ] && [ -w /proc/sys/vm/vfs_cache_pressure ] && echo "$_cp" > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
    [ -n "$_sw" ] && [ -w /proc/sys/vm/swappiness ] && echo "$_sw" > /proc/sys/vm/swappiness 2>/dev/null
    [ -n "$_gm" ] && [ -w /sys/class/drm/card0/gt_min_freq_mhz ] && echo "$_gm" > /sys/class/drm/card0/gt_min_freq_mhz 2>/dev/null
    [ -n "$_gb" ] && [ -w /sys/class/drm/card0/gt_boost_freq_mhz ] && echo "$_gb" > /sys/class/drm/card0/gt_boost_freq_mhz 2>/dev/null
    [ -n "$_pm" ] && [ -w /sys/devices/system/cpu/intel_pstate/min_perf_pct ] && echo "$_pm" > /sys/devices/system/cpu/intel_pstate/min_perf_pct 2>/dev/null
    if [ -n "$_gv" ]; then
      for _gf in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
        [ -w "$_gf" ] && echo "$_gv" > "$_gf" 2>/dev/null
      done
    fi
    rm -f "$ORIG"
  fi
  echo "perf-boost: OFF (restored default priorities, governor, and VM settings)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^PERF_BOOST=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
