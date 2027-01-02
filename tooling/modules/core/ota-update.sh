#!/bin/sh
# MENU-HIDE: 1
# MENU-TITLE: OTA Update from uploaded ZIP
# MENU-DESC: Validates /tmp/.ndg_ota.zip in RAM, updates the USB stick (preserving ndg-settings.conf), and refreshes RAM hub pages.
NDG_NO_SBUS=1 . "$(dirname "$0")/../_common.sh"

ZIP=/tmp/.ndg_ota.zip
STAGE=/tmp/.ndg_ota_stage
STAT=/tmp/.ndg_ota_status.json

set_stat() {
  # $1=state $2=msg
  printf '{"state":"%s","msg":"%s"}\n' "$1" "$2" > "$STAT.tmp" && mv -f "$STAT.tmp" "$STAT"
}

cleanup() {
  rm -rf "$STAGE" "$ZIP"
}

set_stat "installing" "Pruefe ZIP-Datei..."
[ -s "$ZIP" ] || { set_stat "error" "Keine Update-ZIP gefunden"; exit 1; }
[ -n "${USB_ROOT:-}" ] && [ -d "$USB_ROOT" ] && [ -w "$USB_ROOT" ] || {
  set_stat "error" "USB-Stick nicht beschreibbar ($USB_ROOT)"
  cleanup; exit 1
}

rm -rf "$STAGE"
mkdir -p "$STAGE"
set_stat "installing" "Entpacke im RAM..."

if command -v busybox >/dev/null 2>&1 && busybox unzip -o -q "$ZIP" -d "$STAGE" 2>>"$L"; then
  :
elif command -v unzip >/dev/null 2>&1 && unzip -o -q "$ZIP" -d "$STAGE" 2>>"$L"; then
  :
else
  set_stat "error" "Entpacken fehlgeschlagen (ZIP defekt?)"
  cleanup; exit 1
fi

# Support both flat ZIP (payload.sh at root) and single-subfolder ZIP
SRC="$STAGE"
if [ ! -f "$SRC/payload.sh" ]; then
  for _d in "$STAGE"/*; do
    if [ -d "$_d" ] && [ -f "$_d/payload.sh" ]; then
      SRC="$_d"
      break
    fi
  done
fi

if [ ! -s "$SRC/payload.sh" ] || [ ! -s "$SRC/ndg_runner.sh" ] || [ ! -d "$SRC/modules" ] || [ ! -d "$SRC/bin" ]; then
  set_stat "error" "Ungueltige NDG-ZIP (payload.sh / modules / bin fehlt)"
  cleanup; exit 1
fi

NEWVER=$(sed -n 's/^NDG_VER=//p; s/^ver=//p' "$SRC/ndg-build.conf" 2>/dev/null | head -n 1)
[ -n "$NEWVER" ] || NEWVER="neu"

set_stat "installing" "Kopiere $NEWVER auf USB-Stick (Einstellungen bleiben erhalten)..."
# Copy everything EXCEPT ndg-settings.conf so user tweaks & preferences are preserved
for _item in payload.sh ndg_runner.sh run_stuff.sh ndg-build.conf ndg-files.lst ndg-settings.default.conf ndg-support.conf README.txt; do
  [ -f "$SRC/$_item" ] && cp -f "$SRC/$_item" "$USB_ROOT/$_item" 2>>"$L"
done
for _dir in bin modules homescreen-pages payloads; do
  if [ -d "$SRC/$_dir" ]; then
    mkdir -p "$USB_ROOT/$_dir"
    cp -rf "$SRC/$_dir/." "$USB_ROOT/$_dir/" 2>>"$L"
  fi
done
sync

# Refresh RAM hub pages & RAM runtime (/tmp/.ndg_rt) immediately so UI/diag/Material updates take effect right away
if [ -d /tmp/.ndg_hs ] && [ -d "$USB_ROOT/homescreen-pages" ]; then
  for _f in "$USB_ROOT"/homescreen-pages/Ndg*.qml "$USB_ROOT"/homescreen-pages/*.js "$USB_ROOT"/homescreen-pages/*.json; do
    [ -f "$_f" ] && cp -f "$_f" /tmp/.ndg_hs/ 2>/dev/null
  done
fi
for _rt in /tmp/.ndg_rt /tmp/.ndg_code; do
  if [ -d "$_rt" ] && [ "$_rt" != "$USB_ROOT" ]; then
    cp -rf "$USB_ROOT/bin/." "$_rt/bin/" 2>/dev/null || true
    cp -rf "$USB_ROOT/modules/." "$_rt/modules/" 2>/dev/null || true
    cp -rf "$USB_ROOT/homescreen-pages/." "$_rt/homescreen-pages/" 2>/dev/null || true
    for _c in ndg-build.conf ndg-settings.default.conf ndg-support.conf; do
      [ -f "$USB_ROOT/$_c" ] && cp -f "$USB_ROOT/$_c" "$_rt/$_c" 2>/dev/null || true
    done
  fi
done
# Seed any newly shipped tap endpoints in /tmp/.ndg_tap so new actions work immediately without rebooting
if [ -d /tmp/.ndg_tap ]; then
  for _tf in "$USB_ROOT"/modules/*/*.sh; do
    [ -f "$_tf" ] || continue
    _ta=${_tf##*/}; _ta=${_ta%.sh}
    case "$_ta" in _*) continue ;; esac
    _tm=${_tf%/*}; _tm=${_tm##*/}
    [ -e "/tmp/.ndg_tap/$_tm.$_ta" ] || echo tap > "/tmp/.ndg_tap/$_tm.$_ta" 2>/dev/null
  done
fi

# Unmount any retired instant-ui / camera binds from earlier versions, then apply updated Material modules
(
  for _old in \
    /app/share/AppHomeScreen/qml_new2.0/component/QMainScreenAnimation.qml \
    /app/share/AppHomeScreen/qml_new2.0/component/common/QPopupAnimationItem.qml \
    /app/share/AppCamera/qml/CameraMainRVM.qml \
    /app/share/AppCamera/qml/component/PDW_New.qml \
    /app/share/AppCamera/qml/component/MButton_New.qml
  do
    grep -Fq " $_old " /proc/mounts 2>/dev/null && { umount "$_old" 2>/dev/null || umount -l "$_old" 2>/dev/null; }
  done
  if [ -f "$USB_ROOT/bin/ndg_canrx" ] && [ -d /tmp/.ndg ]; then
    _crx=$(pidof ndg_canrx 2>/dev/null)
    if [ -n "$_crx" ]; then
      kill -TERM $_crx 2>/dev/null || true
      sleep 1
    fi
    cp -f "$USB_ROOT/bin/ndg_canrx" /tmp/.ndg/ndg_canrx 2>/dev/null && chmod 0755 /tmp/.ndg/ndg_canrx
    _lraw=$(sed -n 's/^LOG_RAW=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    [ -x /tmp/.ndg/ndg_canrx ] && NDG_LOG_RAW="${_lraw:-0}" /tmp/.ndg/ndg_canrx /tmp/.ndg_can.json - 0 >>"$L" 2>&1 </dev/null &
  fi
  [ -f "$USB_ROOT/modules/core/perf-boost.sh" ] && L="$L" sh "$USB_ROOT/modules/core/perf-boost.sh" apply
  [ -f "$USB_ROOT/modules/core/material-vol.sh" ] && L="$L" sh "$USB_ROOT/modules/core/material-vol.sh" apply
  [ -f "$USB_ROOT/modules/core/material-ui.sh" ] && L="$L" sh "$USB_ROOT/modules/core/material-ui.sh" apply
  [ -f "$USB_ROOT/modules/core/material-extras.sh" ] && L="$L" sh "$USB_ROOT/modules/core/material-extras.sh" apply
  [ -f "$USB_ROOT/modules/core/speed-vol.sh" ] && L="$L" NDG_CODE="$USB_ROOT" USB_ROOT="$USB_ROOT" sh "$USB_ROOT/modules/core/speed-vol.sh" apply
  [ -f "$USB_ROOT/modules/core/oil-notify.sh" ] && L="$L" NDG_CODE="$USB_ROOT" USB_ROOT="$USB_ROOT" sh "$USB_ROOT/modules/core/oil-notify.sh" apply
  _hsp_before=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  [ -f "$USB_ROOT/modules/n-mode/_refresh_qml.sh" ] && L="$L" NDG_CODE="$USB_ROOT" USB_ROOT="$USB_ROOT" sh "$USB_ROOT/modules/n-mode/_refresh_qml.sh"
  _hsp_after=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  if [ -n "$_hsp_before" ] && [ "$_hsp_before" = "$_hsp_after" ] && [ -f "$USB_ROOT/modules/core/reload-homescreen.sh" ]; then
    L="$L" NDG_CODE="$USB_ROOT" USB_ROOT="$USB_ROOT" sh "$USB_ROOT/modules/core/reload-homescreen.sh" >/dev/null 2>&1 || true
  fi
) >/dev/null 2>&1 &

cleanup
set_stat "done" "Update auf $NEWVER erfolgreich auf USB installiert! (QML live aktualisiert; voller Neustart bei naechster Zuendung)"
echo "ota-update: updated $USB_ROOT to $NEWVER" >>"$L"
exit 0
