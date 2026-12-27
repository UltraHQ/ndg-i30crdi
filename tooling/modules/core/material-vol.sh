#!/bin/sh
# RAM-only Material 3 Volume Slider OSD for Gen5W AppOSDManager (qml_new2.0).
# Replaces the stock grey volume bar with a sleek centered Material pill + smooth fade/slide & animated bar.
# Toggling OFF unmounts both QML files and restarts AppOSDManager so stock OSD returns immediately without reboot.
L="${L:-/dev/null}"
D=/tmp/.ndg_material_vol
MSTATE=/tmp/.ndg_mounts
BASE=/app/share/AppOSDManager/qml_new2.0

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

ensure_dbus() {
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && return 0
  if [ -r /tmp/session_appmgr.env ]; then
    _a=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1 | tr -d '"'\''')
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  fi
  for _proc in AppLauncher AppOSDManager AppHomeScreen; do
    _pp=$(pidof "$_proc" 2>/dev/null | cut -d' ' -f1)
    [ -n "$_pp" ] || continue
    _a=$(tr '\0' '\n' < "/proc/$_pp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  done
  return 1
}

# Reload AppOSDManager cleanly via com.lge.avn.applauncher (terminate + launch).
# NEVER use raw kill -TERM: AppLauncher does not auto-respawn AppOSDManager!
restart_osd() {
  _app=AppOSDManager
  _bin=/app/bin/AppOSDManager
  _ifc=com.lge.avn.applauncher.request
  _p=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
  [ -n "$_p" ] || { echo "material-vol: $_app not running yet (will load bound QML on start)" >>"$L"; return 0; }
  if ! ensure_dbus; then
    echo "material-vol: WARN no DBUS_SESSION_BUS_ADDRESS; keeping $_app pid $_p alive" >>"$L"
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
    echo "material-vol: WARN unknown APPID for $_app (pid $_p); skipping restart" >>"$L"
    return 1
  ;; esac
  echo "material-vol: reloading $_app (app id $_id, old pid $_p) via applauncher" >>"$L"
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
    echo "material-vol: $_app back as pid $_np" >>"$L"
    return 0
  fi
  echo "material-vol: WARN $_app did not restart cleanly" >>"$L"
  return 1
}

write_qml() {
  mkdir -p "$D"
  cat > "$D/mainVolume.qml" <<'EOF'
import QtQuick 2.0

Item {
    id: main
    x: 0; y: 0; width: DEVICE_WIDTH; height: 75
    property bool hiding: false

    Item {
        id: osdWrap
        x: 0; y: -14; width: parent.width; height: parent.height
        opacity: 0.0

        Loader {
            id: volumeLoader
            x: 0; y: 0; width: parent.width; height: parent.height
            source: ""
            MouseArea {
                anchors.fill: parent
                onClicked: { console.log("volume clicked!!") }
            }
        }
    }

    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: osdWrap; property: "opacity"; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: osdWrap; property: "y"; to: 0; duration: 190; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: osdWrap; property: "opacity"; to: 0.0; duration: 200; easing.type: Easing.InCubic }
            NumberAnimation { target: osdWrap; property: "y"; to: -10; duration: 200; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                main.hiding = false
                volumeLoader.source = ""
                volumeLoader.visible = false
                AppOSDEngine.osdTimeOut(DISPLAY, 2, 22, 0)
            }
        }
    }

    function openOrUpdate(resetTimer) {
        hideAnim.stop()
        main.hiding = false
        if (volumeLoader.source == "") {
            osdWrap.opacity = 0.0
            osdWrap.y = -14
            volumeLoader.source = "osdVolume.qml"
        }
        volumeLoader.visible = true
        if (osdWrap.opacity < 0.99 || osdWrap.y !== 0) showAnim.restart()
        if (resetTimer) volumedelay(AppOSDEngine.getVTimeOut())
    }

    Connections {
        target: AppOSDEngine
        onOsdVolumeData: {
            if (DISPLAY !== display && display !== 0) return
            openOrUpdate(true)
        }
        onOsdVolumeDataUpdate: {
            if (DISPLAY !== display && display !== 0) return
            openOrUpdate(false)
        }
        onOsdVolumeClear: {
            volumetimer.stop()
            showAnim.stop()
            hideAnim.stop()
            main.hiding = false
            osdWrap.opacity = 0.0
            volumeLoader.source = ""
            volumeLoader.visible = false
            AppOSDEngine.osdTimeOut(DISPLAY, 2, 22, 1)
        }
        onDisplayOff: {
            volumetimer.stop()
            showAnim.stop()
            hideAnim.stop()
            main.hiding = false
            osdWrap.opacity = 0.0
            volumeLoader.source = ""
            volumeLoader.visible = false
            AppOSDEngine.osdTimeOut(DISPLAY, 2, 22, 1)
        }
    }

    Connections {
        target: OSDManager
        onUpdateTimer: {
            volumedelay(AppOSDEngine.getVTimeOut())
        }
    }

    function volumedelay(delayTime) {
        volumetimer.stop()
        volumetimer.interval = Math.max(600, delayTime * 100)
        volumetimer.repeat = false
        volumetimer.start()
    }

    Timer {
        id: volumetimer
        onTriggered: {
            if (!main.hiding && volumeLoader.visible) {
                main.hiding = true
                showAnim.stop()
                hideAnim.restart()
            } else {
                volumeLoader.source = ""
                volumeLoader.visible = false
                AppOSDEngine.osdTimeOut(DISPLAY, 2, 22, 0)
            }
        }
    }
}
EOF

  cat > "$D/osdVolume.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.VOLUME_HEIGHT

    property int maxVol: (OSDManager.maxVolumeValue > 0) ? OSDManager.maxVolumeValue : (AppOSDEngine.maxVolume > 0 ? AppOSDEngine.maxVolume : 45)
    property int curVol: {
        var n = parseInt(OSDManager.volumeStringB, 10)
        return (isNaN(n) || n < 0) ? 0 : n
    }
    property bool muted: OSDManager.isVMute || curVol === 0
    property real ratio: Math.max(0.0, Math.min(1.0, maxVol > 0 ? (curVol / maxVol) : 0.0))
    property bool isVoiceOrCall: OSDManager.volumeMode === 63 || OSDManager.volumeMode === 70 || OSDManager.volumeMode === 52 || OSDManager.volumeMode === 51
    property color accentColor: muted ? "#F06A5B" : (isVoiceOrCall ? "#5BD17A" : "#64B5F6")
    property int pillW: DEVICE_WIDTH === 1920 ? 960 : 760

    function getIcon(index) {
        return AppOSDEngine.OSDIconFile(index)
    }

    // Subtle drop shadow behind the Material pill
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10; width: root.pillW + 4; height: 58; radius: 29
        color: "#55000000"
    }

    // Material 3 dark elevated pill
    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        y: 7; width: root.pillW; height: 58; radius: 29
        color: "#EB15181E"
        border.color: root.muted ? "#55F06A5B" : "#34FFFFFF"
        border.width: 1

        // Left: source icon + label
        Item {
            id: leftBox
            anchors.left: parent.left; anchors.leftMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            width: DEVICE_WIDTH === 1920 ? 255 : 195
            height: parent.height

            QThemeImage {
                id: srcIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                themeSource: getIcon(OSDManager.volumeMode)
                visible: source != "" && OSDManager.volumeMode !== 67
            }

            Text {
                id: srcText
                anchors.left: srcIcon.visible ? srcIcon.right : parent.left
                anchors.leftMargin: srcIcon.visible ? 10 : 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                font.family: ConstantModel.CubeR
                font.pixelSize: DEVICE_WIDTH === 1920 ? 24 : 21
                color: "#E8ECF2"
                text: OSDManager.volumeStringA + AppOSDEngine.language
            }
        }

        // Right: speaker icon + numeric badge
        Item {
            id: rightBox
            anchors.right: parent.right; anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            width: 108; height: parent.height

            QThemeImage {
                id: spkIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 39; height: 62
                fillMode: Image.PreserveAspectFit
                smooth: true
                themeSource: root.muted ? ConstantModel.co_ic_vol_off : ConstantModel.co_ic_vol_on
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 60; height: 34; radius: 17
                color: root.muted ? "#38F06A5B" : "#22FFFFFF"
                Text {
                    anchors.centerIn: parent
                    font.family: ConstantModel.CubeR
                    font.pixelSize: 22
                    font.bold: true
                    color: root.muted ? "#F06A5B" : "#FFFFFF"
                    text: root.muted ? "0" : String(root.curVol)
                }
            }
        }

        // Center: Material 3 animated track + filled pill + glowing thumb
        Item {
            id: sliderBox
            anchors.left: leftBox.right; anchors.leftMargin: 16
            anchors.right: rightBox.left; anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            height: 28

            // Track background
            Rectangle {
                id: trackBg
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 10; radius: 5
                color: "#2B313C"

                // Active fill with smooth Material easing
                Rectangle {
                    id: trackFill
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height; radius: 5
                    width: root.muted ? 0 : Math.max(10, Math.round(parent.width * root.ratio))
                    color: root.accentColor
                    Behavior on width {
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }
            }

            // Smooth Material thumb knob
            Rectangle {
                id: thumb
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: 11
                x: Math.max(0, Math.min(parent.width - width, trackFill.width - width / 2))
                color: "#F6F8FA"
                border.color: root.accentColor
                border.width: 3
                opacity: root.muted ? 0.55 : 1.0
            }
        }
    }
}
EOF

  cat > "$D/osdGeneralMedia.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.STATUSBAR_HEIGHT > 0 ? ConstantModel.STATUSBAR_HEIGHT : 90

    property int priority: AppOSDEngine.getPriority()
    property string srcStr: qsTr(AppOSDEngine.getStringA()) + AppOSDEngine.language
    property string titleStr: qsTr(AppOSDEngine.getStringB()) + AppOSDEngine.language
    property string artistStr: qsTr(AppOSDEngine.getStringC()) + AppOSDEngine.language
    property string extraStr: qsTr(AppOSDEngine.getStringD()) + AppOSDEngine.language
    property bool hasArtist: artistStr !== ""
    property bool hasExtra: extraStr !== ""
    property color accentColor: priority === 1 ? "#F06A5B" : "#64B5F6"
    property int pillW: DEVICE_WIDTH === 1920 ? 1140 : 880

    function getIcon(index) {
        if (priority === 1) return "image://AppOSDManager/general/co_ic_warning.png"
        if (priority === 2) return "image://AppOSDManager/general/co_ic_warning_red.png"
        return AppOSDEngine.OSDIconFile(index)
    }

    Item {
        id: wrap
        anchors.fill: parent
        y: -14
        opacity: 0.0

        // Soft elevation shadow
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 13; width: root.pillW + 4; height: 64; radius: 32
            color: "#55000000"
        }

        // Material 3 dark media pill
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW; height: 64; radius: 32
            color: "#EB15181E"
            border.color: root.priority === 1 ? "#66F06A5B" : "#34FFFFFF"
            border.width: 1

            // Left: Material source chip (Bluetooth / USB / Radio / AA)
            Rectangle {
                id: srcChip
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                height: 40; radius: 20
                width: Math.min(DEVICE_WIDTH === 1920 ? 270 : 210, Math.max(96, srcLabel.implicitWidth + (srcIcon.visible ? 44 : 28)))
                color: root.priority === 1 ? "#38F06A5B" : "#2264B5F6"
                border.color: root.priority === 1 ? "#55F06A5B" : "#4464B5F6"
                border.width: 1

                QThemeImage {
                    id: srcIcon
                    anchors.left: parent.left; anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    themeSource: getIcon(AppOSDEngine.getInfo())
                    visible: source != ""
                }

                Text {
                    id: srcLabel
                    anchors.left: srcIcon.visible ? srcIcon.right : parent.left
                    anchors.leftMargin: srcIcon.visible ? 8 : 14
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    font.family: "FONT_BOLD"
                    font.pixelSize: 20
                    color: root.priority === 1 ? "#F06A5B" : "#90CAF9"
                    textFormat: Text.PlainText
                    text: root.srcStr
                }
            }

            // Right: optional extra badge (track / channel number)
            Rectangle {
                id: extraBadge
                visible: root.hasExtra
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: 34; radius: 17
                width: visible ? Math.min(130, extraTxt.implicitWidth + 24) : 0
                color: "#20FFFFFF"
                Text {
                    id: extraTxt
                    anchors.centerIn: parent
                    font.family: ConstantModel.CubeR
                    font.pixelSize: 19
                    color: "#D0D7E2"
                    textFormat: Text.PlainText
                    text: root.extraStr
                }
            }

            // Center: Track title + artist
            Item {
                anchors.left: srcChip.right; anchors.leftMargin: 18
                anchors.right: extraBadge.visible ? extraBadge.left : parent.right
                anchors.rightMargin: extraBadge.visible ? 14 : 24
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height

                Column {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.hasArtist ? 2 : 0

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        font.family: ConstantModel.CubeR
                        font.pixelSize: root.hasArtist ? 24 : 26
                        font.bold: true
                        color: root.priority === 1 ? "#F06A5B" : "#F4F7FA"
                        textFormat: Text.PlainText
                        text: root.titleStr
                    }

                    Text {
                        visible: root.hasArtist
                        width: parent.width
                        elide: Text.ElideRight
                        font.family: ConstantModel.CubeR
                        font.pixelSize: 19
                        color: "#9AA7BA"
                        textFormat: Text.PlainText
                        text: root.artistStr
                    }
                }
            }
        }
    }

    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: wrap; property: "opacity"; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: wrap; property: "y"; to: 0; duration: 190; easing.type: Easing.OutCubic }
    }

    Component.onCompleted: showAnim.start()
}
EOF
}

do_on() {
  [ -d "$BASE" ] || { echo "material-vol: $BASE not found (non-new2.0 GUI), skipping" >>"$L"; return 0; }
  write_qml
  _changed=0
  for _f in mainVolume.qml osdVolume.qml; do
    _t="$BASE/$_f"
    [ -f "$_t" ] || continue
    if is_mnt "$_t"; then continue; fi
    if mount --bind "$D/$_f" "$_t" 2>>"$L"; then
      echo "$_t" >> "$MSTATE"
      _changed=1
    fi
  done
  for _f in osdGeneralMedia_A.qml osdGeneralMedia_B.qml osdGeneralMedia_Usb.qml; do
    _t="$BASE/$_f"
    [ -f "$_t" ] || continue
    if is_mnt "$_t"; then continue; fi
    if mount --bind "$D/osdGeneralMedia.qml" "$_t" 2>>"$L"; then
      echo "$_t" >> "$MSTATE"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_osd
  fi
  echo "material-vol: ON (Material 3 volume & media pills bound on $BASE)" >>"$L"
}

do_off() {
  _changed=0
  for _f in mainVolume.qml osdVolume.qml osdGeneralMedia_A.qml osdGeneralMedia_B.qml osdGeneralMedia_Usb.qml; do
    _t="$BASE/$_f"
    if is_mnt "$_t"; then
      umount "$_t" 2>>"$L" || umount -l "$_t" 2>>"$L"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_osd
  fi
  echo "material-vol: OFF (stock volume & media OSD restored)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_VOL=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
