#!/bin/sh
# RAM-only toggle to unhide Bass Boost (POWER_BASS 0x0b) & Live Dynamic (0x1f) in AppSetup -> Sound -> Advanced.
# Never modifies /app or /rw_data; uses /tmp/.ndg_sound + mount --bind. Unplug/reboot or setting 0 = 100% stock.
SD=/tmp/.ndg_sound
_APP=/app/share/AppSetup
_TREE=qml_new2.0
BASE="$_APP/$_TREE/sound"
MSTATE=/tmp/.ndg_mounts
L="${L:-/dev/null}"

is_mnt() { grep -q " $1 " /proc/mounts 2>/dev/null; }

F1="$BASE/Q_AppSettingSoundAdvanced.qml"
F2="$BASE/OptionalsAdvanced/Q_AppSettingSoundBassBoost.qml"
F3="$BASE/OptionalsAdvanced/Q_AppSettingSoundLiveDynamic.qml"

do_off() {
  for _f in "$F1" "$F2" "$F3"; do
    if is_mnt "$_f"; then umount "$_f" 2>/dev/null || umount -l "$_f" 2>/dev/null; fi
  done
  rm -rf "$SD"
  echo "sound-hidden: OFF (AppSetup Sound Advanced restored to stock)" >>"$L"
}

do_on() {
  [ -f "$F1" ] && [ -f "$F2" ] && [ -f "$F3" ] || { echo "sound-hidden: skip (qml_new2.0 sound QML missing)" >>"$L"; return 0; }
  mkdir -p "$SD"
  if ! is_mnt "$F2"; then
    sed 's/property bool isSupport: AppSettingModel\.modelSound\.isSupportBASSMode !== __OFF/property bool isSupport: true/' "$F2" > "$SD/bass.qml"
    if grep -q "property bool isSupport: true" "$SD/bass.qml" && mount --bind "$SD/bass.qml" "$F2" 2>>"$L"; then
      echo "$F2" >> "$MSTATE"
    fi
  fi
  if ! is_mnt "$F3"; then
    sed -e 's/property bool isSupportCheckBox: AppSettingModel\.modelSound\.isSupportLiveDynamic === __CHECKBOX/property bool isSupportCheckBox: true/' \
        -e 's/property bool isSupport: AppSettingModel\.modelSound\.isSupportLiveDynamic !== __OFF/property bool isSupport: true/' "$F3" > "$SD/livedyn.qml"
    if grep -q "property bool isSupport: true" "$SD/livedyn.qml" && mount --bind "$SD/livedyn.qml" "$F3" 2>>"$L"; then
      echo "$F3" >> "$MSTATE"
    fi
  fi
  if ! is_mnt "$F1"; then
    awk '
      /contentHeight: bassBoostLoader\.height/ {
        sub(/contentHeight: bassBoostLoader\.height/, "contentHeight: ndgLiveDynLoader.height + bassBoostLoader.height")
      }
      /id: bassBoostLoader/ {
        print "            id: ndgLiveDynLoader"
        print "            anchors.top: parent.top"
        print "            height: (ndgLiveDynLoader.item !== null) ? ndgLiveDynLoader.item.height : 0"
        print "            source: \"./OptionalsAdvanced/Q_AppSettingSoundLiveDynamic.qml\""
        print "        }"
        print "        Loader{"
      }
      /anchors\.top: parent\.top\/\/qlsAndLdLoader\.bottom/ {
        sub(/anchors\.top: parent\.top\/\/qlsAndLdLoader\.bottom/, "anchors.top: ndgLiveDynLoader.bottom")
      }
      /source: AppSettingModel\.modelSound\.isSupportBASSMode/ {
        sub(/source: AppSettingModel\.modelSound\.isSupportBASSMode \? "\.\/OptionalsAdvanced\/Q_AppSettingSoundBassBoost\.qml" : ""/, "source: \"./OptionalsAdvanced/Q_AppSettingSoundBassBoost.qml\"")
      }
      { print }
    ' "$F1" > "$SD/adv.qml"
    if grep -q "ndgLiveDynLoader" "$SD/adv.qml" && mount --bind "$SD/adv.qml" "$F1" 2>>"$L"; then
      echo "$F1" >> "$MSTATE"
    fi
  fi
  echo "sound-hidden: ON (Bass Boost & Live Dynamic unhidden in Setup -> Sound -> Advanced)" >>"$L"
}

case "${1:-apply}" in
  on|1) do_on ;;
  off|0) do_off ;;
  *)
    _v=$(sed -n 's/^SOUND_HIDDEN_UI=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "$_v" = "1" ]; then do_on; else do_off; fi
    ;;
esac
