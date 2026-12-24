#!/bin/sh
# RAM-only physical button remapper for Gen5W (i30 PDe):
#   HARDKEY_REMAP=1:
#     MEDIA (NotifyKeyFrontPannelEvent 0x14 release 0x01) -> bring AppHomeScreen FG + toggle Admin (NDG Hub)
#     NAV   (NotifyKeyFrontPannelEvent 0x17 release 0x01) -> bring AppHomeScreen FG + open Factory N-Mode
#   GEMINI_SHORT_VR=1:
#     Steering Voice PTT (NotifyKeySWRCEvent 0x41 short release 0x01) -> send Long-Press VR (0x198, 2) to AppProjection (Gemini)
# Zero /app or /rw_data writes.
PIDF=/tmp/.ndg_hardkey.pid
CMD=/tmp/.ndg_key_cmd
HKL=/tmp/.ndg_hardkey.log
LAST=/tmp/.ndg_hardkey.last
L="${L:-/dev/null}"

stop_hk() {
  if [ -f "$PIDF" ]; then
    for _p in $(cat "$PIDF" 2>/dev/null); do kill "$_p" 2>/dev/null; done
    rm -f "$PIDF"
  fi
}

get_sbus() {
  _hp=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  _sb=""
  [ -n "$_hp" ] && _sb=$(tr '\0' '\n' < "/proc/$_hp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
  [ -z "$_sb" ] && [ -f /tmp/session_appmgr.env ] && _sb=$(sed -n 's/^export DBUS_SESSION_BUS_ADDRESS=//p;s/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1)
  printf '%s' "$_sb"
}

fg_homescreen() {
  _hp=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  [ -n "$_hp" ] || return 0
  _sb=$(get_sbus)
  _id=$(tr '\0' '\n' < "/proc/$_hp/environ" 2>/dev/null | sed -n 's/^APPID=\([0-9]*\)$/\1/p' | head -n 1)
  if [ -n "$_sb" ] && [ -n "$_id" ]; then
    DBUS_SESSION_BUS_ADDRESS="$_sb" dbus-send --session --dest=com.lge.hyundai.avn.appmanager /transition com.lge.avn.appmanager.screentransition.request int32:0 int32:"$_id" >/dev/null 2>&1
  fi
}

trigger_gemini() {
  _sb=$(get_sbus)
  [ -n "$_sb" ] || return 0
  # Send PTT (0x198 = 408) Long-Press (status 2) to AppProjection so Gemini / Google Assistant launches immediately
  DBUS_SESSION_BUS_ADDRESS="$_sb" dbus-send --session --dest=com.lge.hkmc.avn.appprojection / com.lge.avn.appmanager.appbase.swrckey int32:408 int32:2 >/dev/null 2>&1
}

cfg_on() {
  _v=$(sed -n "s/^$1=\\([01]\\)\$/\\1/p" /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
  [ "${_v:-1}" = "1" ]
}

run_loop() {
  _seq=0
  _in_arr=0
  _kind=""
  _b0=""
  _b1=""
  dbus-monitor --system \
    "type='signal',interface='com.lge.car.micom.can',member='NotifyKeyFrontPannelEvent',eavesdrop='true'" \
    "type='signal',interface='com.lge.car.micom.can',member='NotifyKeySWRCEvent',eavesdrop='true'" 2>/dev/null | while IFS= read -r _line; do
    case "$_line" in
      *"NotifyKeyFrontPannelEvent"*) _kind="fp" ;;
      *"NotifyKeySWRCEvent"*)        _kind="swrc" ;;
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
          _ts=$(date +%H:%M:%S 2>/dev/null || echo 0)
          echo "$_ts $_kind $_b0 $_b1" >> "$HKL" 2>/dev/null
          printf '%s %s %s (%s)\n' "$_kind" "${_b0:-?}" "${_b1:-?}" "$_ts" > "$LAST"
          if [ "$_kind" = "fp" ] && cfg_on HARDKEY_REMAP; then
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
          elif [ "$_kind" = "swrc" ] && cfg_on GEMINI_SHORT_VR; then
            if [ "$_b0" = "41" ] && [ "$_b1" = "01" ]; then
              sleep 0.08 2>/dev/null || usleep 80000 2>/dev/null || true
              trigger_gemini
            fi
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
  printf 'listening (press MEDIA / NAV / Voice)\n' > "$LAST"
  ( run_loop ) >/dev/null 2>&1 </dev/null &
  _p=$!
  echo "$_p" > "$PIDF"
  echo "hardkey-remap: started (pid=$_p; MEDIA->Admin, NAV->N-Mode, SWRC PTT->Gemini)" >>"$L"
}

case "${1:-apply}" in
  start|on|1) start_hk ;;
  stop|off|0) stop_hk; printf 'stopped\n' > "$LAST"; echo "hardkey-remap: stopped" >>"$L" ;;
  *)
    if cfg_on HARDKEY_REMAP || cfg_on GEMINI_SHORT_VR; then start_hk; else stop_hk; fi
    ;;
esac
