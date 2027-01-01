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

    function doOpenOrUpdate(resetTimer) {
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

    function openOrUpdate(resetTimer) {
        // If already visible (user is actively turning knob/steering buttons), update immediately with zero XHR overhead.
        if (volumeLoader.visible) {
            doOpenOrUpdate(resetTimer)
            return
        }
        // Silent OSD suppression for NDG Speed-Dependent Volume auto-steps (/tmp/.ndg_svol_quiet = epoch-ms deadline).
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState !== XMLHttpRequest.DONE) return
                var until = parseInt((x.responseText || "").replace(/[^0-9]/g, ""), 10)
                if (!isNaN(until) && Date.now() < until) {
                    if (!volumeLoader.visible) AppOSDEngine.osdTimeOut(DISPLAY, 2, 22, 0)
                    return
                }
                doOpenOrUpdate(resetTimer)
            }
            x.open("GET", "file:///tmp/.ndg_svol_quiet", true)
            x.send()
            return
        } catch (e) {}
        doOpenOrUpdate(resetTimer)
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
    property string volTitleLower: String(OSDManager.volumeStringA || "").toLowerCase()
    property bool isEmergencyCall: OSDManager.volumeMode === 252 || OSDManager.volumeMode === 253
        || volTitleLower.indexOf("notruf") !== -1
        || volTitleLower.indexOf("emergency") !== -1
        || volTitleLower.indexOf("urgence") !== -1
        || volTitleLower.indexOf("emergencia") !== -1
        || volTitleLower.indexOf("emergenza") !== -1
        || volTitleLower === "sos"
    property bool isCallVolume: isEmergencyCall
        || (OSDManager.volumeMode >= 700 && OSDManager.volumeMode <= 704)
        || volTitleLower.indexOf("telefon") !== -1
        || volTitleLower.indexOf("telefoon") !== -1
        || volTitleLower.indexOf("telefón") !== -1
        || volTitleLower.indexOf("teléfono") !== -1
        || volTitleLower.indexOf("téléphone") !== -1
        || volTitleLower.indexOf("phone") !== -1
        || volTitleLower.indexOf("puhelin") !== -1
        || volTitleLower.indexOf("anruf") !== -1
        || volTitleLower.indexOf("klingelton") !== -1
        || volTitleLower.indexOf("ringtone") !== -1
        || volTitleLower.indexOf("ringetone") !== -1
        || volTitleLower.indexOf("ringsignal") !== -1
        || volTitleLower.indexOf("sonnerie") !== -1
        || volTitleLower.indexOf("suoneria") !== -1
        || volTitleLower.indexOf("beltoon") !== -1
        || volTitleLower.indexOf("dzwonek") !== -1
        || volTitleLower.indexOf("zil sesi") !== -1
    property bool isVoiceOrCall: isCallVolume || OSDManager.volumeMode === 63 || OSDManager.volumeMode === 70
    property color accentColor: (muted || isEmergencyCall) ? "#F06A5B" : (isVoiceOrCall ? "#5BD17A" : "#64B5F6")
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
        border.color: (root.muted || root.isEmergencyCall) ? "#55F06A5B" : (root.isCallVolume ? "#445BD17A" : "#34FFFFFF")
        border.width: 1

        // Left: source icon (or Material phone handset icon during calls) + label
        Item {
            id: leftBox
            anchors.left: parent.left; anchors.leftMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            width: DEVICE_WIDTH === 1920 ? 255 : 195
            height: parent.height

            Canvas {
                id: callIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30
                visible: root.isCallVolume
                property color iconColor: root.accentColor
                onIconColorChanged: if (visible) requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                Component.onCompleted: if (visible) requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    if (!ctx) return
                    ctx.reset()
                    var s = width / 24.0
                    ctx.scale(s, s)
                    ctx.fillStyle = String(iconColor)
                    ctx.beginPath()
                    ctx.moveTo(19.23, 15.26)
                    ctx.lineTo(16.69, 14.97)
                    ctx.bezierCurveTo(16.08, 14.90, 15.48, 15.11, 15.05, 15.54)
                    ctx.lineTo(13.21, 17.38)
                    ctx.bezierCurveTo(10.38, 15.94, 8.06, 13.63, 6.62, 10.79)
                    ctx.lineTo(8.47, 8.94)
                    ctx.bezierCurveTo(8.90, 8.51, 9.11, 7.91, 9.04, 7.30)
                    ctx.lineTo(8.75, 4.78)
                    ctx.bezierCurveTo(8.63, 3.77, 7.78, 3.01, 6.76, 3.01)
                    ctx.lineTo(5.03, 3.01)
                    ctx.bezierCurveTo(3.90, 3.01, 2.96, 3.95, 3.03, 5.08)
                    ctx.bezierCurveTo(3.56, 13.62, 10.39, 20.44, 18.92, 20.97)
                    ctx.bezierCurveTo(20.05, 21.04, 20.99, 20.10, 20.99, 18.97)
                    ctx.lineTo(20.99, 17.24)
                    ctx.bezierCurveTo(21.00, 16.23, 20.24, 15.38, 19.23, 15.26)
                    ctx.closePath()
                    ctx.fill()
                }
            }

            QThemeImage {
                id: srcIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                themeSource: getIcon(OSDManager.volumeMode)
                visible: !root.isCallVolume && source != "" && OSDManager.volumeMode !== 67
            }

            Text {
                id: srcText
                anchors.left: callIcon.visible ? callIcon.right : (srcIcon.visible ? srcIcon.right : parent.left)
                anchors.leftMargin: (callIcon.visible || srcIcon.visible) ? 10 : 0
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
    property int pillW: DEVICE_WIDTH === 1920 ? 1380 : 1020

    function getIcon(index) {
        if (priority === 1) return "image://AppOSDManager/general/co_ic_warning.png"
        if (priority === 2) return "image://AppOSDManager/general/co_ic_warning_red.png"
        return AppOSDEngine.OSDIconFile(index)
    }

    Item {
        id: wrap
        anchors.fill: parent
        y: 0
        opacity: 1.0

        // Soft elevation shadow
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW + 4; height: 74; radius: 37
            color: "#55000000"
        }

        // Material 3 dark media pill
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            y: 7; width: root.pillW; height: 74; radius: 37
            color: "#EB15181E"
            border.color: root.priority === 1 ? "#66F06A5B" : "#34FFFFFF"
            border.width: 1

            // Left: Material source chip (Bluetooth / USB / Radio / AA)
            Rectangle {
                id: srcChip
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: 44; radius: 22
                width: Math.min(DEVICE_WIDTH === 1920 ? 280 : 210, Math.max(96, srcLabel.implicitWidth + (srcIcon.visible ? 44 : 28)))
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
                    spacing: root.hasArtist ? 3 : 0

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        font.family: ConstantModel.CubeR
                        font.pixelSize: root.hasArtist ? 23 : 26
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
                        font.pixelSize: 18
                        color: "#9AA7BA"
                        textFormat: Text.PlainText
                        text: root.artistStr
                    }
                }
            }
        }
    }
}
EOF

  # Centered Material 3 Toast / Alert Pill (used for osdGeneral.qml & osdAlert.qml)
  cat > "$D/osdGeneralToast.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.STATUSBAR_HEIGHT > 0 ? ConstantModel.STATUSBAR_HEIGHT : 90

    property int priority: AppOSDEngine.getPriority()
    property int infoCode: AppOSDEngine.getInfo()
    property string rawB: AppOSDEngine.getStringB()
    property bool hasGreenDot: infoCode === 902 || rawB.indexOf("\uD83D\uDFE2") === 0
    property bool isNdgOk: infoCode === 901 || infoCode === 902 || hasGreenDot
    property bool isNdgWarn: infoCode === 903
    property bool isNdgAlert: infoCode === 904
    property string msgStr: {
        var s = rawB + AppOSDEngine.language
        if (s === "Auto defog system On") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_AUTO_DEFOG_ON_OSD")
        if (s === "Auto defog system Off") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_AUTO_DEFOG_OFF_OSD")
        if (s === "Smart ventilation On") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_SMART_VENTILATION_ON_OSD")
        if (s === "Smart ventilation Off") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_SMART_VENTILATION_OFF_OSD")
        if (s === "Air clean system On") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_AIR_CLEAN_ON_OSD")
        if (s === "Air clean system Off") return qsTranslate("QMLTranslationModel", "STR_CLIMATE_AIR_CLEAN_OFF_OSD")
        var clean = rawB.replace(/^\uD83D\uDFE2\s*/, "")
        return qsTr(clean) + AppOSDEngine.language
    }
    property bool isWarn: priority === 1 || priority === 2 || isNdgAlert
    property bool hasAnyIcon: icon.visible || ndgToastGlyph.visible
    property int maxPillW: DEVICE_WIDTH === 1920 ? 1520 : 1120
    property int pillW: Math.min(maxPillW, Math.max(400, msgTxt.implicitWidth + (hasAnyIcon ? 114 : 74)))

    function getThemeIcon() {
        if (priority === 1 || isNdgAlert) return "image://AppOSDManager/general/co_ic_warning.png"
        if (priority === 2) return "image://AppOSDManager/general/co_ic_warning_red.png"
        if (infoCode === 903) return "image://AppOSDManager/general/co_ic_warning.png"
        return AppOSDEngine.OSDIconFile(infoCode)
    }

    Item {
        id: wrap
        anchors.fill: parent
        y: -14; opacity: 0.0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW + 4; height: 74; radius: 37
            color: "#55000000"
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 7; width: root.pillW; height: 74; radius: 37
            color: "#EB15181E"
            border.color: root.isWarn ? "#77F06A5B" : (root.isNdgOk ? "#555BD17A" : (root.isNdgWarn ? "#66FFB74D" : "#34FFFFFF"))
            border.width: 1

            Rectangle {
                id: iconChip
                visible: root.hasAnyIcon
                anchors.left: parent.left; anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
                width: 44; height: 44; radius: 22
                color: root.isWarn ? "#33F06A5B" : (root.isNdgOk ? "#295BD17A" : (root.isNdgWarn ? "#2EFFB74D" : "#2264B5F6"))

                QThemeImage {
                    id: icon
                    anchors.centerIn: parent
                    width: 26; height: 26
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    themeSource: root.getThemeIcon()
                    visible: !ndgToastGlyph.visible && source != ""
                }

                Canvas {
                    id: ndgToastGlyph
                    anchors.centerIn: parent
                    width: 24; height: 24
                    visible: root.isNdgOk
                    onVisibleChanged: if (visible) requestPaint()
                    Component.onCompleted: if (visible) requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        if (!ctx) return
                        ctx.reset()
                        ctx.strokeStyle = "#5BD17A"
                        ctx.fillStyle = "#5BD17A"
                        if (root.hasGreenDot) {
                            ctx.fillStyle = "#34D399"
                            ctx.beginPath()
                            ctx.arc(12, 12, 9.0, 0, Math.PI * 2)
                            ctx.fill()
                            ctx.fillStyle = "#6EE7B7"
                            ctx.beginPath()
                            ctx.arc(9.4, 9.2, 3.0, 0, Math.PI * 2)
                            ctx.fill()
                        } else {
                            ctx.lineWidth = 2.6
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            ctx.beginPath()
                            ctx.moveTo(5.0, 12.5)
                            ctx.lineTo(9.8, 17.2)
                            ctx.lineTo(19.0, 7.5)
                            ctx.stroke()
                        }
                    }
                }
            }

            Text {
                id: msgTxt
                anchors.left: iconChip.visible ? iconChip.right : parent.left
                anchors.leftMargin: iconChip.visible ? 16 : 28
                anchors.right: parent.right; anchors.rightMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: iconChip.visible ? Text.AlignLeft : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.family: "FONT_BOLD"
                font.pixelSize: lineCount > 1 ? 19 : 24
                color: root.isWarn ? "#FF8A7A" : "#F4F7FA"
                textFormat: Text.PlainText
                text: root.msgStr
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

  # Material 3 Radio / DAB & 2-Line Source+Message Pill (osdGeneralDAB.qml & osdGeneral_2_line.qml + NDG Notifications)
  cat > "$D/osdGeneralSourceLine.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.STATUSBAR_HEIGHT > 0 ? ConstantModel.STATUSBAR_HEIGHT : 90

    property int priority: AppOSDEngine.getPriority()
    property int infoCode: AppOSDEngine.getInfo()
    property string rawB: AppOSDEngine.getStringB()
    property bool hasGreenDot: infoCode === 902 || rawB.indexOf("\uD83D\uDFE2") === 0
    property bool isNdgOk: infoCode === 901 || infoCode === 902 || hasGreenDot
    property bool isNdgWarn: infoCode === 903
    property bool isNdgAlert: infoCode === 904 || priority === 1
    property string srcStr: qsTr(AppOSDEngine.getStringA()) + AppOSDEngine.language
    property string bodyStr: qsTr(rawB.replace(/^\uD83D\uDFE2\s*/, "")) + AppOSDEngine.language
    property bool isFocusEvt: AppOSDEngine.getEvent() === 41
    property int pillW: DEVICE_WIDTH === 1920 ? 1380 : 1020

    function getIcon(index) {
        if (priority === 1 || infoCode === 904) return "image://AppOSDManager/general/co_ic_warning.png"
        if (priority === 2) return "image://AppOSDManager/general/co_ic_warning_red.png"
        if (infoCode === 903) return "image://AppOSDManager/general/co_ic_warning.png"
        return AppOSDEngine.OSDIconFile(index)
    }

    Item {
        id: wrap
        anchors.fill: parent
        y: -12; opacity: 0.0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW + 4; height: 74; radius: 37
            color: "#55000000"
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 7; width: root.pillW; height: 74; radius: 37
            color: "#EB15181E"
            border.color: root.isNdgAlert ? "#66F06A5B" : (root.isNdgOk ? "#555BD17A" : (root.isNdgWarn ? "#66FFB74D" : "#34FFFFFF"))
            border.width: 1

            Rectangle {
                id: srcChip
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: 44; radius: 22
                property bool hasChipIcon: infoIcon.visible || ndgChipGlyph.visible
                width: Math.min(DEVICE_WIDTH === 1920 ? 290 : 220, Math.max(96, srcLabel.implicitWidth + (hasChipIcon ? 46 : 28)))
                color: root.isNdgAlert ? "#38F06A5B" : (root.isNdgOk ? "#295BD17A" : (root.isNdgWarn ? "#2EFFB74D" : "#2264B5F6"))
                border.color: root.isNdgAlert ? "#55F06A5B" : (root.isNdgOk ? "#525BD17A" : (root.isNdgWarn ? "#55FFB74D" : "#4464B5F6"))
                border.width: 1

                QThemeImage {
                    id: infoIcon
                    anchors.left: parent.left; anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    themeSource: root.getIcon(root.infoCode)
                    visible: !ndgChipGlyph.visible && source != ""
                }

                Canvas {
                    id: ndgChipGlyph
                    anchors.left: parent.left; anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22
                    visible: root.isNdgOk
                    onVisibleChanged: if (visible) requestPaint()
                    Component.onCompleted: if (visible) requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        if (!ctx) return
                        ctx.reset()
                        var s = width / 24.0
                        ctx.scale(s, s)
                        ctx.strokeStyle = "#5BD17A"
                        ctx.fillStyle = "#5BD17A"
                        if (root.hasGreenDot) {
                            ctx.fillStyle = "#34D399"
                            ctx.beginPath()
                            ctx.arc(12, 12, 9.0, 0, Math.PI * 2)
                            ctx.fill()
                            ctx.fillStyle = "#6EE7B7"
                            ctx.beginPath()
                            ctx.arc(9.4, 9.2, 3.0, 0, Math.PI * 2)
                            ctx.fill()
                        } else {
                            ctx.lineWidth = 2.6
                            ctx.lineCap = "round"
                            ctx.lineJoin = "round"
                            ctx.beginPath()
                            ctx.moveTo(5.0, 12.5)
                            ctx.lineTo(9.8, 17.2)
                            ctx.lineTo(19.0, 7.5)
                            ctx.stroke()
                        }
                    }
                }

                Text {
                    id: srcLabel
                    anchors.left: srcChip.hasChipIcon ? (ndgChipGlyph.visible ? ndgChipGlyph.right : infoIcon.right) : parent.left
                    anchors.leftMargin: srcChip.hasChipIcon ? 8 : 14
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    font.family: "FONT_BOLD"
                    font.pixelSize: 20
                    color: root.isNdgAlert ? "#F06A5B" : (root.isNdgOk ? "#6FE38E" : (root.isNdgWarn ? "#FFCA73" : "#90CAF9"))
                    textFormat: Text.PlainText
                    text: root.srcStr
                }
            }

            QThemeImage {
                id: rightIcon
                anchors.right: parent.right; anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? 28 : 0; height: 28
                fillMode: Image.PreserveAspectFit
                smooth: true
                themeSource: AppOSDEngine.OSDIconFile(AppOSDEngine.getIcon1())
                visible: source != ""
            }

            Text {
                anchors.left: srcChip.right; anchors.leftMargin: 18
                anchors.right: rightIcon.visible ? rightIcon.left : parent.right
                anchors.rightMargin: rightIcon.visible ? 14 : 24
                anchors.verticalCenter: parent.verticalCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.family: ConstantModel.CubeR
                font.pixelSize: lineCount > 1 ? 20 : 25
                font.bold: true
                color: root.isFocusEvt ? "#64B5F6" : "#F4F7FA"
                textFormat: Text.PlainText
                text: root.bodyStr
            }
        }
    }

    ParallelAnimation {
        id: showAnim
        NumberAnimation { target: wrap; property: "opacity"; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
        NumberAnimation { target: wrap; property: "y"; to: 0; duration: 180; easing.type: Easing.OutCubic }
    }
    Component.onCompleted: showAnim.start()
}
EOF

  # Material 3 Centered Dual-String Pill (osdGeneralCenter.qml)
  cat > "$D/osdGeneralCenter.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.STATUSBAR_HEIGHT > 0 ? ConstantModel.STATUSBAR_HEIGHT : 90
    property int priority: AppOSDEngine.getPriority()
    property string strB: qsTr(AppOSDEngine.getStringB()) + AppOSDEngine.language
    property string strC: qsTr(AppOSDEngine.getStringC()) + AppOSDEngine.language
    property int maxPillW: DEVICE_WIDTH === 1920 ? 1480 : 1100
    property int pillW: Math.min(maxPillW, Math.max(400, cRow.width + 64))

    function getThemeIcon() {
        if (priority === 1) return "image://AppOSDManager/general/co_ic_warning.png"
        if (priority === 2) return "image://AppOSDManager/general/co_ic_warning_red.png"
        return AppOSDEngine.OSDIconFile(AppOSDEngine.getInfo())
    }

    Item {
        id: wrap
        anchors.fill: parent
        y: -14; opacity: 0.0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW + 4; height: 74; radius: 37
            color: "#55000000"
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 7; width: root.pillW; height: 74; radius: 37
            color: "#EB15181E"
            border.color: root.priority === 1 ? "#66F06A5B" : "#34FFFFFF"
            border.width: 1

            Row {
                id: cRow
                anchors.centerIn: parent
                spacing: 14
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: "FONT_BOLD"; font.pixelSize: 24
                    color: root.priority === 1 ? "#FF8A7A" : "#F4F7FA"
                    textFormat: Text.PlainText; text: root.strB
                }
                QThemeImage {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; fillMode: Image.PreserveAspectFit; smooth: true
                    themeSource: root.getThemeIcon()
                    visible: source != ""
                }
                Text {
                    visible: root.strC !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: "FONT_BOLD"; font.pixelSize: 24
                    color: "#90CAF9"
                    textFormat: Text.PlainText; text: root.strC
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

  # Material 3 Audio Off Pill (osdAVOff.qml)
  cat > "$D/osdAVOff.qml" <<'EOF'
import QtQuick 2.0
import AppStatusbar_Enum 1.0
import "component"

Item {
    id: root
    x: 0; y: 0; width: DEVICE_WIDTH; height: ConstantModel.STATUSBAR_HEIGHT > 0 ? ConstantModel.STATUSBAR_HEIGHT : 90
    property int priority: AppOSDEngine.getPriority()
    property bool hasPrev: AppOSDEngine.isPreviousAudioSourceAvOff
    property string strA: qsTr(AppOSDEngine.getStringA()) + AppOSDEngine.language
    property string strB: qsTr(AppOSDEngine.getStringB()) + AppOSDEngine.language
    property int pillW: hasPrev ? (DEVICE_WIDTH === 1920 ? 960 : 760) : Math.min(820, Math.max(320, singleTxt.implicitWidth + 64))

    Item {
        id: wrap
        anchors.fill: parent
        y: -14; opacity: 0.0

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 13; width: root.pillW + 4; height: 64; radius: 32
            color: "#55000000"
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10; width: root.pillW; height: 64; radius: 32
            color: "#EB15181E"
            border.color: "#34FFFFFF"
            border.width: 1

            Rectangle {
                id: chipA
                visible: root.hasPrev
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                height: 40; radius: 20
                width: visible ? Math.min(240, Math.max(96, chipATxt.implicitWidth + 28)) : 0
                color: "#26F06A5B"
                border.color: "#4AF06A5B"; border.width: 1
                Text {
                    id: chipATxt
                    anchors.centerIn: parent
                    font.family: "FONT_BOLD"; font.pixelSize: 20
                    color: "#FF9E92"; textFormat: Text.PlainText; text: root.strA
                }
            }

            Text {
                visible: root.hasPrev
                anchors.left: chipA.right; anchors.leftMargin: 18
                anchors.right: parent.right; anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight; font.family: ConstantModel.CubeR; font.pixelSize: 24; font.bold: true
                color: "#F4F7FA"; textFormat: Text.PlainText; text: root.strB
            }

            Text {
                id: singleTxt
                visible: !root.hasPrev
                anchors.centerIn: parent
                width: parent.width - 48
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                font.family: "FONT_BOLD"; font.pixelSize: 25
                color: "#F4F7FA"; textFormat: Text.PlainText; text: root.strA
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
  for _pair in \
    "mainVolume.qml:mainVolume.qml" \
    "osdVolume.qml:osdVolume.qml" \
    "osdGeneralMedia.qml:osdGeneralMedia_A.qml" \
    "osdGeneralMedia.qml:osdGeneralMedia_B.qml" \
    "osdGeneralMedia.qml:osdGeneralMedia_Usb.qml" \
    "osdGeneralToast.qml:osdGeneral.qml" \
    "osdGeneralToast.qml:osdAlert.qml" \
    "osdGeneralSourceLine.qml:osdGeneralDAB.qml" \
    "osdGeneralSourceLine.qml:osdGeneral_2_line.qml" \
    "osdGeneralCenter.qml:osdGeneralCenter.qml" \
    "osdAVOff.qml:osdAVOff.qml"
  do
    _src="$D/${_pair%%:*}"
    _t="$BASE/${_pair#*:}"
    [ -s "$_src" ] && [ -f "$_t" ] || continue
    if is_mnt "$_t"; then continue; fi
    if mount --bind "$_src" "$_t" 2>>"$L"; then
      echo "$_t" >> "$MSTATE"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_osd
  fi
  echo "material-vol: ON (Material 3 volume, media, radio/DAB, alert & general OSD pills bound on $BASE)" >>"$L"
}

do_off() {
  _changed=0
  for _f in mainVolume.qml osdVolume.qml osdGeneralMedia_A.qml osdGeneralMedia_B.qml osdGeneralMedia_Usb.qml osdGeneral.qml osdAlert.qml osdGeneralDAB.qml osdGeneral_2_line.qml osdGeneralCenter.qml osdAVOff.qml; do
    _t="$BASE/$_f"
    if is_mnt "$_t"; then
      umount "$_t" 2>>"$L" || umount -l "$_t" 2>>"$L"
      _changed=1
    fi
  done
  if [ "$_changed" = 1 ]; then
    restart_osd
  fi
  echo "material-vol: OFF (stock volume & general OSDs restored)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_VOL=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
