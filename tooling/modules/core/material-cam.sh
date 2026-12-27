#!/bin/sh
# RAM-only Material 3 Reverse Camera UI for Gen5W AppCamera.
# - Removes the "Check surroundings for your safety" warning text overlay (idAlert1txt + Glow)
# - Restyles the left camera sidebar & buttons into elevated Material 3 dark squircle pills
# - Softens the right PDW/PDC panel background to Material 3 dark surface (#11151C)
# Toggling OFF unmounts all bind-mounts and reloads AppCamera cleanly via AppLauncher (100% stock).
L="${L:-/dev/null}"
D=/tmp/.ndg_material_cam
MSTATE=/tmp/.ndg_mounts
BASE=/app/share/AppCamera/qml

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

ensure_dbus() {
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && return 0
  if [ -r /tmp/session_appmgr.env ]; then
    _a=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1 | tr -d '"'\''')
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  fi
  for _proc in AppLauncher AppCamera AppHomeScreen; do
    _pp=$(pidof "$_proc" 2>/dev/null | cut -d' ' -f1)
    [ -n "$_pp" ] || continue
    _a=$(tr '\0' '\n' < "/proc/$_pp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  done
  return 1
}

restart_cam() {
  _app=AppCamera
  _bin=/app/bin/AppCamera
  _ifc=com.lge.avn.applauncher.request
  _p=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
  [ -n "$_p" ] || { echo "material-cam: $_app not running yet (will load bound QML on start)" >>"$L"; return 0; }
  if ! ensure_dbus; then
    echo "material-cam: WARN no DBUS_SESSION_BUS_ADDRESS; keeping $_app pid $_p alive" >>"$L"
    return 1
  fi
  _id=$(tr '\0' '\n' < "/proc/$_p/environ" 2>/dev/null | sed -n 's/^APPID=\([0-9]*\)$/\1/p' | head -n 1)
  if [ -z "$_id" ]; then
    for _f in /log_data/AppLauncher.log /log_data/AppLauncher.log.1 /log_data/AppLauncher*.log; do
      [ -f "$_f" ] || continue
      _id=$(grep "Name : $_app" "$_f" 2>/dev/null | tail -n 1 | sed -n 's/.*AppID : \([0-9]*\),.*/\1/p')
      [ -n "$_id" ] && break
    done
  fi
  case "$_id" in ''|*[!0-9]*)
    echo "material-cam: WARN unknown APPID for $_app (pid $_p); skipping restart" >>"$L"
    return 1
  ;; esac
  echo "material-cam: reloading $_app (app id $_id, old pid $_p) via applauncher" >>"$L"
  dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request "$_ifc.terminate" "int32:$_id" >>"$L" 2>&1 || true
  _i=0; while [ $_i -lt 10 ] && [ -d "/proc/$_p" ]; do sleep 1; _i=$((_i+1)); done
  _np=""
  for _try in 1 2 3; do
    _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
    dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request "$_ifc.launch" "int32:$_id" "string:$_app" "string:$_bin" >>"$L" 2>&1 || true
    _j=0; while [ $_j -lt 6 ]; do sleep 1; _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1); { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break; _j=$((_j+1)); done
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
  done
  if [ -n "$_np" ] && [ "$_np" != "$_p" ]; then
    echo "material-cam: $_app back as pid $_np" >>"$L"
    return 0
  fi
  echo "material-cam: WARN $_app did not restart cleanly" >>"$L"
  return 1
}

write_qml() {
  mkdir -p "$D"

  # 1. Patch stock CameraMainRVM.qml in RAM: hide safety warning text + Glow, Material 3 surface tones
  if [ -f "$BASE/CameraMainRVM.qml" ] && ! is_mnt "$BASE/CameraMainRVM.qml"; then
    awk '
      /id:[[:space:]]*idAlert1txt/ { in_alert=1 }
      /Glow[[:space:]]*\{/ { if (in_alert) in_glow=1 }
      in_alert && /visible:[[:space:]]*!canDB\.isRSPA/ {
        sub(/visible:[[:space:]]*!canDB\.isRSPA/, "visible: false")
      }
      in_glow && /\}/ { in_alert=0; in_glow=0 }
      /color:[[:space:]]*isCameraSettingOn \? "transparent" : "black"/ {
        sub(/"black"/, "\"#11151C\"")
      }
      /color:[[:space:]]*\(cppToqml\.isECO\)\?\(\(cppToqml\.dayNightSuffix === "#GUI_NIGHT"\) \? colorInfo\.blackECO:colorInfo\.whiteECO\):colorInfo\.black/ {
        print "                color: \"#0F131A\""
        next
      }
      { print }
    ' "$BASE/CameraMainRVM.qml" > "$D/CameraMainRVM.qml"
  fi

  # 2. Patch stock PDW_New.qml background to match Material 3 right surface (#11151C)
  if [ -f "$BASE/component/PDW_New.qml" ] && ! is_mnt "$BASE/component/PDW_New.qml"; then
    awk '
      /id:[[:space:]]*ibackBGPDW/ { in_bg=1 }
      in_bg && /color:[[:space:]]*"black"/ {
        sub(/"black"/, "\"#11151C\"")
        in_bg=0
      }
      { print }
    ' "$BASE/component/PDW_New.qml" > "$D/PDW_New.qml"
  fi

  # 3. Material 3 squircle pill replacement for MButton_New.qml (preserves all stock properties/signals/states)
  cat > "$D/MButton_New.qml" <<'EOF'
import QtQuick 2.0
import "../system" as MSystem
import "../component" as MComp

MComponent {
    id: container

    MSystem.ColorInfo { id: colorInfo }
    MSystem.StringInfo { id: stringInfo }

    signal keyDimmed();
    signal keyOrTouchPressed();
    signal touchReleased();

    property bool active: false
    property string buttonName: ""

    property int buttonWidth: container.width
    property int buttonHeight: container.height
    property string bgImage: ""
    property string bgImagePress: ""
    property string bgImageActive: ""
    property string bgImageFocus: ""
    property string bgImageFocusLeft: ""
    property string bgImageFocusEnd: ""
    property string bgImageFocusPress: bgImagePress

    property int fgImageX: 0
    property int fgImageY: 0
    property int fgImageWidth: 0
    property int fgImageHeight: 0
    property bool fgImageVisible: true
    property string fgImage: ""
    property string fgImagePress: fgImage
    property string fgImageActive: fgImage
    property string fgImageFocus: fgImage
    property string fgImageFocusPress: fgImage

    property string firstText: ""
    property int firstTextSize: 24
    property int firstTextX: 0
    property int firstTextY: 0
    property int firstTextWidth: buttonWidth
    property int firstTextHeight: buttonHeight
    property string firstTextStyle: stringInfo.fontName
    property string firstTextPressStyle: stringInfo.fontName
    property string firstTextAlies: "Center"
    property string firstTextElide: "None"
    property bool firstTextVisible: true
    property bool firstTextEnabled: true
    property color firstTextColor: "#E8ECF2"
    property color firstTextPressColor: "#FFFFFF"
    property color firstTextFocusPressColor: "#64B5F6"
    property color firstTextSelectedColor: "#FFFFFF"
    property color firstDimmedTextColor: colorInfo.dimmedGrey
    property bool firstTextBold: false

    property bool isSelected: false
    property bool isPressAndHold: false
    property bool isExit: false
    property bool isPressed: false

    property int txtPaintedWidth: txtFirstText.paintedWidth

    property bool isLeftMenu: false
    property int menuIndex: 0

    opacity: mEnabled ? 1.0 : 0.48

    // Hidden compatibility stub so stock states work without warnings
    Item {
        id: backGround
        property string themeSource: ""
        visible: false
    }

    // Material 3 dark elevated squircle button surface
    Rectangle {
        id: m3Card
        anchors.fill: parent
        anchors.margins: 4
        radius: Math.min(26, Math.floor(Math.min(width, height) / 3))
        color: !mEnabled ? "#131720"
               : (container.isPressed ? "#2B4A73"
               : (container.isSelected ? "#203B5E" : "#1B212C"))
        border.color: !mEnabled ? "#18FFFFFF"
                      : ((container.isPressed || container.isSelected) ? "#64B5F6" : "#2EFFFFFF")
        border.width: (container.isPressed || container.isSelected) ? 2 : 1
        z: 0

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    // Focus ring
    Rectangle {
        id: idFocusImage
        anchors.fill: m3Card
        radius: m3Card.radius
        color: "transparent"
        border.color: "#64B5F6"
        border.width: 2
        visible: mEnabled && container.activeFocus
        z: 1
    }

    // Original camera icon preserved cleanly
    MComp.MImage {
        id: imgFgImage
        x: fgImageX
        y: fgImageY
        width: fgImageWidth
        height: fgImageHeight
        themeSource: fgImage
        visible: fgImageVisible
        z: 3
    }

    Text {
        id: txtFirstText
        text: firstText
        x: firstTextX
        y: firstTextY
        width: firstTextWidth
        height: firstTextHeight
        color: container.dimmed ? firstDimmedTextColor : firstTextColor
        font.family: (container.isPressed) ? (cppToqml.isGenesis ? stringInfo.fontBold : firstTextPressStyle) : firstTextStyle
        font.pixelSize: firstTextSize
        font.bold: firstTextBold
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: {
            if (firstTextAlies == "Right") { Text.AlignRight }
            else if (firstTextAlies == "Left") { Text.AlignLeft }
            else { Text.AlignHCenter }
        }
        wrapMode: Text.WordWrap
        visible: firstTextVisible
        clip: true
        enabled: firstTextEnabled
        z: 4
    }

    onSelectKeyPressed: {
        if (container.dimmed) { container.state = "dimmed"; keyDimmed(); }
        else if (container.mEnabled) { container.state = "keyPress"; keyOrTouchPressed(); }
        else { container.state = "disabled"; }
    }

    onSelectKeyReleased: {
        if (container.dimmed) { container.state = "dimmed"; }
        else if (container.mEnabled) { if (active != true) container.state = "keyReless"; }
        else { container.state = "disabled"; }
    }

    onPressed: {
        isPressed = true;
        if (container.dimmed) { container.state = "dimmed"; keyDimmed(); }
        else { keyOrTouchPressed(); isExit = false; }
    }

    onPressAndHold: {}

    onReleased: {
        container.state = "released";
        if (!isPressAndHold && !isExit) idAppMain.playBeep();
        isPressAndHold = false;
        if (!isExit) touchReleased();
        isExit = false;
        isPressed = false;
    }

    onExited: {
        container.state = "released";
        isPressAndHold = false;
        isPressed = false;
        isExit = true;
    }

    states: [
        State {
            name: 'pressed'; when: isMousePressed()
            PropertyChanges { target: backGround; themeSource: bgImagePress; }
            PropertyChanges { target: imgFgImage; themeSource: fgImagePress; }
        },
        State {
            name: 'active'; when: container.isSelected
            PropertyChanges { target: backGround; themeSource: bgImageActive; }
            PropertyChanges { target: imgFgImage; themeSource: fgImageActive; }
        },
        State {
            name: 'keyPress'
            PropertyChanges { target: backGround; themeSource: bgImagePress; }
            PropertyChanges { target: imgFgImage; themeSource: fgImagePress; }
        },
        State {
            name: 'dimmed'; when: container.dimmed
            PropertyChanges { target: txtFirstText; color: firstDimmedTextColor; }
        },
        State {
            name: 'disabled'; when: !mEnabled
            PropertyChanges { target: txtFirstText; color: colorInfo.disableGrey; }
            PropertyChanges { target: backGround; themeSource: bgImage; }
            PropertyChanges { target: imgFgImage; themeSource: fgImage; }
        }
    ]
}
EOF
}

do_on() {
  [ -d "$BASE" ] || { echo "material-cam: $BASE not found, skipping" >>"$L"; return 0; }
  write_qml
  _changed=0
  for _pair in "CameraMainRVM.qml:$BASE/CameraMainRVM.qml" "PDW_New.qml:$BASE/component/PDW_New.qml" "MButton_New.qml:$BASE/component/MButton_New.qml"; do
    _src="$D/${_pair%%:*}"
    _t="${_pair#*:}"
    [ -s "$_src" ] && [ -f "$_t" ] || continue
    if is_mnt "$_t"; then continue; fi
    if mount --bind "$_src" "$_t" 2>>"$L"; then
      echo "$_t" >> "$MSTATE"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_cam
  fi
  echo "material-cam: ON (Material 3 Reverse Camera UI + safety text removed)" >>"$L"
}

do_off() {
  _changed=0
  for _t in "$BASE/CameraMainRVM.qml" "$BASE/component/PDW_New.qml" "$BASE/component/MButton_New.qml"; do
    if is_mnt "$_t"; then
      umount "$_t" 2>>"$L" || umount -l "$_t" 2>>"$L"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_cam
  fi
  echo "material-cam: OFF (stock Reverse Camera restored)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_CAM=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
