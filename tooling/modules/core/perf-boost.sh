#!/bin/sh
# RAM-only Performance Boost for Gen5W (100% watchdog-safe; never kills or deletes anything on /app).
# Raises UI/AA CPU priority, moves background loggers/scanners to idle CPU+I/O, and tunes VM cache pressure.
ORIG=/tmp/.ndg_perf_orig
L="${L:-/dev/null}"

HI_PROCS="AppHomeScreen AppProjection"
LO_PROCS="dlt-daemon dlt-system dlt-receive TmsVcrmApp AppSDS AppVH MediaBrowser lightmediascanner"

has_ionice() { command -v ionice >/dev/null 2>&1; }

apply_once() {
  for _n in $HI_PROCS; do
    for _p in $(pidof "$_n" 2>/dev/null); do
      renice -n -5 -p "$_p" >/dev/null 2>&1 || renice -5 "$_p" >/dev/null 2>&1
    done
  done
  for _n in $LO_PROCS; do
    for _p in $(pidof "$_n" 2>/dev/null); do
      renice -n 19 -p "$_p" >/dev/null 2>&1 || renice 19 "$_p" >/dev/null 2>&1
      has_ionice && ionice -c 3 -p "$_p" >/dev/null 2>&1
    done
  done
  if [ ! -f "$ORIG" ]; then
    _cp=$(cat /proc/sys/vm/vfs_cache_pressure 2>/dev/null || echo "")
    _sw=$(cat /proc/sys/vm/swappiness 2>/dev/null || echo "")
    printf 'CP=%s\nSW=%s\n' "$_cp" "$_sw" > "$ORIG"
  fi
  [ -w /proc/sys/vm/vfs_cache_pressure ] && echo 50 > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
  [ -w /proc/sys/vm/swappiness ] && echo 10 > /proc/sys/vm/swappiness 2>/dev/null
}

do_on() {
  apply_once
  # One delayed pass after 25 s to catch late-booting AppSDS / TmsVcrmApp / AppProjection
  ( sleep 25; apply_once ) >/dev/null 2>&1 </dev/null &
  echo "perf-boost: ON (UI/AA nice -5, bloat nice +19/idle-IO, vfs_cache_pressure=50, swappiness=10)" >>"$L"
}

do_off() {
  for _n in $HI_PROCS $LO_PROCS; do
    for _p in $(pidof "$_n" 2>/dev/null); do
      renice -n 0 -p "$_p" >/dev/null 2>&1 || renice 0 "$_p" >/dev/null 2>&1
      has_ionice && ionice -c 0 -p "$_p" >/dev/null 2>&1
    done
  done
  if [ -f "$ORIG" ]; then
    _cp=$(sed -n 's/^CP=\([0-9]*\)$/\1/p' "$ORIG")
    _sw=$(sed -n 's/^SW=\([0-9]*\)$/\1/p' "$ORIG")
    [ -n "$_cp" ] && [ -w /proc/sys/vm/vfs_cache_pressure ] && echo "$_cp" > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
    [ -n "$_sw" ] && [ -w /proc/sys/vm/swappiness ] && echo "$_sw" > /proc/sys/vm/swappiness 2>/dev/null
    rm -f "$ORIG"
  fi
  echo "perf-boost: OFF (restored default process priorities and VM settings)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^PERF_BOOST=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
