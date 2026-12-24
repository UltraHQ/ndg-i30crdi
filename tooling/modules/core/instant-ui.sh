#!/bin/sh
# RAM-only Instant UI for Gen5W (removes 150-400 ms screen/popup slide-fade animations and touch-input lock).
# Toggling OFF unmounts the bind-mounts live so stock animations return immediately without rebooting.
L="${L:-/dev/null}"
D=/tmp/.ndg_instant_ui
MSTATE=/tmp/.ndg_mounts

TARGETS="
/app/share/AppHomeScreen/qml_new2.0/component/QMainScreenAnimation.qml
/app/share/AppHomeScreen/qml_new2.0/component/common/QPopupAnimationItem.qml
/app/share/AppHomeScreen/qml_new2.0/NMode/Component/QMainScrFadeInAnimation.qml
"

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

do_on() {
  mkdir -p "$D"
  _n=0
  for _q in $TARGETS; do
    [ -f "$_q" ] || continue
    if is_mnt "$_q"; then
      _n=$((_n + 1))
      continue
    fi
    _c="$D/$(basename "$_q")"
    sed -e 's/aniDuration:[[:space:]]*[0-9][0-9]*/aniDuration: 0/g' \
        -e 's/positionTarget\.enabled[[:space:]]*=[[:space:]]*false/positionTarget.enabled = true/g' \
        "$_q" > "$_c"
    if [ -s "$_c" ] && mount --bind "$_c" "$_q" 2>>"$L"; then
      echo "$_q" >> "$MSTATE"
      _n=$((_n + 1))
    fi
  done
  echo "instant-ui: ON (0 ms transitions & zero touch-lock bound on $_n QML animation file(s))" >>"$L"
}

do_off() {
  _n=0
  for _q in $TARGETS; do
    if is_mnt "$_q"; then
      umount "$_q" 2>>"$L" || umount -l "$_q" 2>>"$L"
      _n=$((_n + 1))
    fi
  done
  echo "instant-ui: OFF (unmounted $_n animation file(s); stock transitions restored)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^INSTANT_UI=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
