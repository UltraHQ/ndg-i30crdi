#!/bin/sh
# RAM-only Reverse Camera Safety-Text Removal for Gen5W AppCamera.
# Keeps 100% stock camera UI, colors, and buttons, and NEVER restarts AppCamera at runtime
# (restarting AppCamera breaks the hardware V4L2 video overlay plane -> black screen).
# When enabled (MATERIAL_CAM=1), binds ONLY the hidden idAlert1txt overlay at early boot
# before AppCamera starts; when OFF (default 0), unmounts all camera QML binds.
L="${L:-/dev/null}"
D=/tmp/.ndg_material_cam
MSTATE=/tmp/.ndg_mounts
BASE=/app/share/AppCamera/qml

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

unbind_all() {
  for _t in "$BASE/CameraMainRVM.qml" "$BASE/component/PDW_New.qml" "$BASE/component/MButton_New.qml"; do
    if is_mnt "$_t"; then
      umount "$_t" 2>>"$L" || umount -l "$_t" 2>>"$L"
    fi
  done
}

do_on() {
  [ -d "$BASE" ] || return 0
  # Always remove legacy PDW/MButton binds so camera buttons & background stay 100% stock
  for _t in "$BASE/component/PDW_New.qml" "$BASE/component/MButton_New.qml"; do
    if is_mnt "$_t"; then umount "$_t" 2>>"$L" || umount -l "$_t" 2>>"$L"; fi
  done
  mkdir -p "$D"
  if [ -f "$BASE/CameraMainRVM.qml" ] && ! is_mnt "$BASE/CameraMainRVM.qml"; then
    awk '
      /id:[[:space:]]*idAlert1txt/ { in_alert=1 }
      /Glow[[:space:]]*\{/ { if (in_alert) in_glow=1 }
      in_alert && /visible:[[:space:]]*!canDB\.isRSPA/ {
        sub(/visible:[[:space:]]*!canDB\.isRSPA/, "visible: false")
      }
      in_glow && /\}/ { in_alert=0; in_glow=0 }
      { print }
    ' "$BASE/CameraMainRVM.qml" > "$D/CameraMainRVM.qml"
    if [ -s "$D/CameraMainRVM.qml" ] && mount --bind "$D/CameraMainRVM.qml" "$BASE/CameraMainRVM.qml" 2>>"$L"; then
      echo "$BASE/CameraMainRVM.qml" >> "$MSTATE"
    fi
  fi
  echo "material-cam: ON (safety warning text hidden only; stock camera UI & video preserved, no AppCamera restart)" >>"$L"
}

do_off() {
  unbind_all
  echo "material-cam: OFF (100% stock AppCamera)" >>"$L"
}

case "${1:-apply}" in
  early|on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_CAM=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-0}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
