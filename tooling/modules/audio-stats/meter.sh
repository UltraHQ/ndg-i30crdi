#!/bin/sh
# Live cabin Audio Stats analyzer (RAM-only). Captures shared ALSA dsnoop mic_16k_stereo -> bin/ndg_audiometer.
# Never blocks calls, voice recognition, or playback. Runs only on demand from the Audio page.
. "$(dirname "$0")/../_common.sh"
AD=/tmp/.ndg_aud
AB="$AD/ndg_audiometer"
AR="$AD/arecord"
OUT=/tmp/.ndg_audio.json
ERR="$AD/err.log"
PIDF="$AD/pids"

stop_meter() {
  if [ -f "$PIDF" ]; then
    for _p in $(cat "$PIDF" 2>/dev/null); do kill "$_p" 2>/dev/null; done
    rm -f "$PIDF"
  fi
  for _p in $(pidof ndg_audiometer 2>/dev/null); do kill "$_p" 2>/dev/null; done
  printf '{"run":0,"T":0}\n' > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
}

start_meter() {
  stop_meter
  mkdir -p "$AD"
  if [ ! -x "$AB" ]; then
    for _src in "$NDG_CODE/bin/ndg_audiometer" "$USB_ROOT/bin/ndg_audiometer"; do
      if [ -f "$_src" ]; then cp "$_src" "$AB" && chmod 0755 "$AB"; break; fi
    done
  fi
  if [ ! -x "$AB" ]; then
    printf '{"run":0,"T":0,"err":"bin/ndg_audiometer missing"}\n' > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
    echo "audio-stats: bin/ndg_audiometer missing (NDG_CODE=$NDG_CODE)" >>"$L"; exit 3
  fi
  if [ ! -x /usr/bin/aplay ]; then
    printf '{"run":0,"T":0,"err":"/usr/bin/aplay missing"}\n' > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
    echo "audio-stats: /usr/bin/aplay missing" >>"$L"; exit 3
  fi
  ln -sf /usr/bin/aplay "$AR"
  : > "$ERR"
  _dev="mic_16k_stereo"
  ( "$AR" -D "$_dev" -f S16_LE -r 16000 -c 2 -t raw -q 2>"$ERR" | "$AB" "$OUT" ) >/dev/null 2>&1 </dev/null &
  _shpid=$!
  sleep 1
  if [ -z "$(pidof ndg_audiometer 2>/dev/null)" ]; then
    # Fallback to hw:0,3 if dsnoop alias is unavailable
    _dev="hw:0,3"
    ( "$AR" -D "$_dev" -f S16_LE -r 16000 -c 2 -t raw -q 2>"$ERR" | "$AB" "$OUT" ) >/dev/null 2>&1 </dev/null &
    _shpid=$!
    sleep 1
  fi
  _np=$(pidof ndg_audiometer 2>/dev/null)
  _ap=$(pidof arecord 2>/dev/null)
  if [ -z "$_np" ]; then
    _em=$(head -n 1 "$ERR" 2>/dev/null | tr '"' "'" | cut -c1-80)
    printf '{"run":0,"T":0,"err":"capture failed: %s"}\n' "${_em:-no pcm}" > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
    echo "audio-stats: failed ($_em)" >>"$L"; exit 1
  fi
  echo "$_shpid $_np $_ap" > "$PIDF"
  echo "audio-stats: started on $_dev (pids=$_shpid $_np $_ap)" >>"$L"
}

case "${1:-start}" in
  start) start_meter ;;
  stop)  stop_meter; echo "audio-stats: stopped" >>"$L" ;;
  *)     echo "usage: $0 start|stop" >&2; exit 2 ;;
esac
