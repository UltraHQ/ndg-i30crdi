#!/bin/sh
# Live cabin Audio Stats analyzer (RAM-only). Captures shared ALSA dsnoop mic_16k_stereo -> bin/ndg_audiometer.
# Never blocks calls, voice recognition, or playback. Runs only on demand from the Audio page.
. "$(dirname "$0")/../_common.sh"
AD=/tmp/.ndg_aud
AB="$AD/ndg_audiometer"
AR="$AD/arecord"
OUT=/tmp/.ndg_audio.json
PIDF="$AD/pids"

stop_meter() {
  if [ -f "$PIDF" ]; then
    for _p in $(cat "$PIDF" 2>/dev/null); do kill "$_p" 2>/dev/null; done
    rm -f "$PIDF"
  fi
  printf '{"run":0,"T":0}\n' > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
}

start_meter() {
  stop_meter
  mkdir -p "$AD"
  if [ ! -x "$AB" ] && [ -f "$NDG_ROOT/bin/ndg_audiometer" ]; then
    cp "$NDG_ROOT/bin/ndg_audiometer" "$AB" && chmod 0755 "$AB"
  fi
  [ -x "$AB" ] || { echo "audio-stats: bin/ndg_audiometer missing" >>"$L"; exit 3; }
  [ -x /usr/bin/aplay ] || { echo "audio-stats: /usr/bin/aplay missing" >>"$L"; exit 3; }
  ln -sf /usr/bin/aplay "$AR"
  ( "$AR" -D mic_16k_stereo -f S16_LE -r 16000 -c 2 -t raw -q 2>/dev/null | "$AB" "$OUT" ) >/dev/null 2>&1 </dev/null &
  _shpid=$!
  sleep 1
  _pids="$_shpid $(pidof ndg_audiometer 2>/dev/null) $(pidof arecord 2>/dev/null)"
  echo "$_pids" > "$PIDF"
  echo "audio-stats: started (pids=$_pids)" >>"$L"
}

case "${1:-start}" in
  start) start_meter ;;
  stop)  stop_meter; echo "audio-stats: stopped" >>"$L" ;;
  *)     echo "usage: $0 start|stop" >&2; exit 2 ;;
esac
