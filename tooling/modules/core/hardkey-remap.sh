#!/bin/sh
# RAM-only physical front-panel button remapper for Gen5W (i30 PDe):
#   MEDIA (NotifyKeyFrontPannelEvent 0x14 release 0x01) -> bring AppHomeScreen FG + toggle Admin (NDG Hub)
#   NAV   (NotifyKeyFrontPannelEvent 0x17 release 0x01) -> bring AppHomeScreen FG + open Factory N-Mode
# Toggleable live via HARDKEY_REMAP=1|0 in Tweaks -> SYSTEM. Zero /app or /rw_data writes.
PIDF=/tmp/.ndg_hardkey.pid
CMD=/tmp/.ndg_key_cmd
HKL=/tmp/.ndg_hardkey.log
L="${L:-/dev/null}"

stop_hk() {
  if [ -f "$PIDF" ]; then
    for _p in $(cat "$PIDF" 2>/dev/null); do kill "$_p" 2>/dev/null; done
    rm -f "$PIDF"
  fi
}

fg_homescreen() {
  _hp=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  [ -n "$_hp" ] || return 0
  _sb=$(tr '\0' '\n' < "/proc/$_hp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
  [ -z "$_sb" ] && [ -f /tmp/session_appmgr.env ] && _sb=$(sed -n 's/^export DBUS_SESSION_BUS_ADDRESS=//p;s/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1)
  _id=$(tr '\0' '\n' < "/proc/$_hp/environ" 2>/dev/null | sed -n 's/^APPID=\([0-9]*\)$/\1/p' | head -n 1)
  [ -n "$_sb" ] && [ -n "$_id" ] && DBUS_SESSION_BUS_ADDRESS="$_sb" dbus-send --session --dest=com.lge.avn.appmanager /transition com.lge.avn.appmanager.screentransition.request int32:1 int32:"$_id" int32:0 int32:0 int32:0 >/dev/null 2>&1
}

run_loop() {
  _seq=0
  _in_arr=0
  _b0=""
  _b1=""
  dbus-monitor --system "type='signal',interface='com.lge.car.micom.can',member='NotifyKeyFrontPannelEvent'" 2>/dev/null | while IFS= read -r _line; do
    case "$_line" in
      *"array of bytes ["*)
        _in_arr=1; _b0=""; _b1=""
        for _tok in $_line; do
          case "$_tok" in
            [0-9a-fA-F][0-9a-fA-F])
              if [ -z "$_b0" ]; then _b0=$(echo "$_tok" | tr 'A-F' 'a-f')
              elif [ -z "$_b1" ]; then _b1=$(echo "$_tok" | tr 'A-F' 'a-f')
              fi
              ;;
          esac
        done
        ;;
      *)
        if [ "$_in_arr" = 1 ]; then
          for _tok in $_line; do
            case "$_tok" in
              [0-9a-fA-F][0-9a-fA-F])
                if [ -z "$_b0" ]; then _b0=$(echo "$_tok" | tr 'A-F' 'a-f')
                elif [ -z "$_b1" ]; then _b1=$(echo "$_tok" | tr 'A-F' 'a-f')
                fi
                ;;
            esac
          done
        fi
        ;;
    esac
    case "$_line" in
      *"]"*)
        if [ "$_in_arr" = 1 ]; then
          _in_arr=0
          echo "$(date +%H:%M:%S) key=$_b0 st=$_b1" >> "$HKL" 2>/dev/null
          if [ "$_b0" = "14" ] && [ "$_b1" = "01" ]; then
            _seq=$((_seq + 1))
            sleep 0.15 2>/dev/null || usleep 150000 2>/dev/null || true
            fg_homescreen
            printf 'admin %d\n' "$_seq" > "$CMD.tmp" && mv -f "$CMD.tmp" "$CMD"
          elif [ "$_b0" = "17" ] && [ "$_b1" = "01" ]; then
            _seq=$((_seq + 1))
            sleep 0.15 2>/dev/null || usleep 150000 2>/dev/null || true
            fg_homescreen
            printf 'nmode %d\n' "$_seq" > "$CMD.tmp" && mv -f "$CMD.tmp" "$CMD"
          fi
        fi
        ;;
    esac
  done
}

start_hk() {
  stop_hk
  command -v dbus-monitor >/dev/null 2>&1 || { echo "hardkey-remap: dbus-monitor missing" >>"$L"; return 0; }
  : > "$HKL"
  ( run_loop ) >/dev/null 2>&1 </dev/null &
  _p=$!
  echo "$_p" > "$PIDF"
  echo "hardkey-remap: started (pid=$_p; MEDIA 0x14 -> Admin, NAV 0x17 -> N-Mode)" >>"$L"
}

case "${1:-apply}" in
  start|on|1) start_hk ;;
  stop|off|0) stop_hk; echo "hardkey-remap: stopped (MEDIA & NAV back to stock)" >>"$L" ;;
  *)
    _v=$(sed -n 's/^HARDKEY_REMAP=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then start_hk; else stop_hk; fi
    ;;
esac
