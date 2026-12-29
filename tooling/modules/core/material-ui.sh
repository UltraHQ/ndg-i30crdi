#!/bin/sh
# RAM-only Material 3 System UI Overhaul for Gen5W (qml_new2.0):
# 1. System Popups & Call Banners (SystemPopup/qml_new2.0/Component/common):
#    Upgrades all 45+ NotificationManager popups via QVerticalButton, QHorizontalButton & PopupItem
#    into rounded Material 3 dark cards (radius 28) & pill buttons.
# 2. Right-Side Next-Track / Now-Playing Slide-In Card (MediaWidget/qml_new_gui/qml_new2.0/common)
#    & AssistantWindow dark side panel.
# Note: AppStandbyClock (Welcome/Agreement screen), Top Statusbar, and AppCamera stay 100% stock.
L="${L:-/dev/null}"
D=/tmp/.ndg_material_ui
MSTATE=/tmp/.ndg_mounts

POP_BASE=/app/share/SystemPopup/qml_new2.0/Component/common
AW_BASE=/app/share/AssistantWindow/qml
MW_BASE=/app/plugins/MediaWidget/qml_new_gui/qml_new2.0/common

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

bind_one() {
  _src="$1"; _tgt="$2"
  [ -s "$_src" ] && [ -f "$_tgt" ] || return 1
  is_mnt "$_tgt" && return 0
  if mount --bind "$_src" "$_tgt" 2>>"$L"; then
    echo "$_tgt" >> "$MSTATE"
    return 0
  fi
  return 1
}

unbind_one() {
  _tgt="$1"
  if is_mnt "$_tgt"; then
    umount "$_tgt" 2>>"$L" || umount -l "$_tgt" 2>>"$L"
    return 0
  fi
  return 1
}

ensure_dbus() {
  [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && return 0
  if [ -r /tmp/session_appmgr.env ]; then
    _a=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1 | tr -d '"'\''')
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  fi
  for _proc in AppLauncher NotificationManager AppHomeScreen AppOSDManager; do
    _pp=$(pidof "$_proc" 2>/dev/null | cut -d' ' -f1)
    [ -n "$_pp" ] || continue
    _a=$(tr '\0' '\n' < "/proc/$_pp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
    [ -n "$_a" ] && DBUS_SESSION_BUS_ADDRESS="$_a" && export DBUS_SESSION_BUS_ADDRESS && return 0
  done
  return 1
}

reload_app() {
  _app="$1"
  _bin="/app/bin/$_app"
  _ifc=com.lge.avn.applauncher.request
  _p=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
  [ -n "$_p" ] || return 0
  ensure_dbus || return 1
  _id=$(tr '\0' '\n' < "/proc/$_p/environ" 2>/dev/null | sed -n 's/^APPID=\([0-9]*\)$/\1/p' | head -n 1)
  if [ -z "$_id" ]; then
    for _f in /log_data/AppLauncher.log /log_data/AppLauncher.log.1 /log_data/AppLauncher*.log; do
      [ -f "$_f" ] || continue
      _id=$(grep "Name : $_app" "$_f" 2>/dev/null | tail -n 1 | sed -n 's/.*AppID : \([0-9]*\),.*/\1/p')
      [ -n "$_id" ] && break
    done
  fi
  case "$_id" in ''|*[!0-9]*) return 1 ;; esac
  echo "material-ui: reloading $_app (app id $_id, old pid $_p) via applauncher" >>"$L"
  dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request "$_ifc.terminate" "int32:$_id" >>"$L" 2>&1 || true
  _i=0; while [ $_i -lt 8 ] && [ -d "/proc/$_p" ]; do sleep 1; _i=$((_i+1)); done
  _np=""
  for _try in 1 2 3; do
    _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1)
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
    dbus-send --session --print-reply --reply-timeout=4000 --dest=com.lge.avn.applauncher /Request "$_ifc.launch" "int32:$_id" "string:$_app" "string:$_bin" >>"$L" 2>&1 || true
    _j=0; while [ $_j -lt 5 ]; do sleep 1; _np=$(pidof "$_app" 2>/dev/null | cut -d' ' -f1); { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break; _j=$((_j+1)); done
    { [ -n "$_np" ] && [ "$_np" != "$_p" ]; } && break
  done
  [ -n "$_np" ] && [ "$_np" != "$_p" ] && echo "material-ui: $_app back as pid $_np" >>"$L"
}

write_qml() {
  mkdir -p "$D/pop" "$D/aw" "$D/mw"

  # 1. SystemPopup Material 3 Dialog Frame (QVerticalButton.qml)
  cat > "$D/pop/QVerticalButton.qml" <<'EOF'
import QtQuick 2.0
import "../"

Item {
    id: root

    property alias  label:          text.text
    property alias  labelSize:      text.font.pixelSize
    property alias  labelColor:     text.color
    property alias  labelBold:      text.font.bold
    property alias  labelFont:      text.font.family
    property int    labelYOffset :  0

    property alias btnWidth: top_image.width
    property alias btnHeight: rect.height
    property var topImages: [""]
    property var middleImages: [""]
    property var botImages: [""]
    property bool isSelectedRoot: false
    property int sourceY: 0
    property int sourceX: 0
    property int iconWidth: 0
    property int iconHeight: 0

    Item {
        id: rect
        x: sourceX
        y: sourceY
        width: btnWidth

        QThemeImage {
            id: top_image
            visible: false
            opacity: 0
            width: sourceSize.width
            height: sourceSize.height
            themeSource: topImages[0]
        }

        Rectangle {
            x: -4; y: 6
            width: parent.width + 8
            height: parent.height + 4
            radius: 30
            color: "#66000000"
        }

        Rectangle {
            anchors.fill: parent
            radius: 28
            color: "#F4141923"
            border.color: "#33FFFFFF"
            border.width: 1

            Rectangle {
                anchors.top: parent.top; anchors.topMargin: 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(0, parent.width - 56)
                height: 1
                color: "#2490CAF9"
            }
        }
    }

    Text {
        id: text
        anchors.centerIn: rect
        anchors.verticalCenterOffset: labelYOffset
        font.family: "HKMC_FONT_B"
        color: "#F4F7FC"
    }

    Component.onCompleted: {
        if (width === 0) width = rect.width
        if (height === 0) height = rect.height
    }
}
EOF

  # 2. SystemPopup Material 3 Action Pill Buttons (QHorizontalButton.qml)
  cat > "$D/pop/QHorizontalButton.qml" <<'EOF'
import QtQuick 2.0

QThemeImage {
    id: root
    property var icons: []
    property alias label: text.text
    property alias labelSize: text.font.pixelSize
    property alias mouseAreaEnable: mouse.enabled
    property alias preventStealing: mouse.preventStealing
    property alias txtColor: text.color
    property alias txtWidth: text.contentWidth
    property bool txtElide: false
    property int eventID: -1
    property bool btnFocus: false
    property bool btnPressed: false
    property bool btnDim: false
    property bool clipText: false
    property int textWidth: 0
    property int textHeight: 0
    themeSource: ""
    signal buttonClicked()
    signal buttonRealeased()
    signal buttonCanceled()
    signal buttonPressed()
    signal buttonPressedAndHold()
    property alias mirror: root.mirror

    property alias btnWidth: rect.width
    property alias btnHeight: left_image.height
    property var leftImages: ["","","",""]
    property var middleImages: ["","","",""]
    property var rightImages: ["","","",""]
    property bool isSelectedRoot: false
    property int sourceY: 0
    property int sourceX: 0
    property int iconWidth: 0
    property int iconHeight: 0
    property bool mouseEnable: true
    readonly property int _NORMAL: 0
    readonly property int _PRESSED: 1
    readonly property int _FOCUSED: 2
    readonly property int _DIM: 3

    property int state: btnDim ? _DIM : (btnPressed ? _PRESSED : _NORMAL)

    Item {
        id: rect
        x: sourceX
        y: sourceY
        width: btnWidth
        height: btnHeight

        QThemeImage {
            id: left_image
            visible: false
            opacity: 0
            width: sourceSize.width
            height: sourceSize.height
            themeSource: root.leftImages[root.state]
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Math.min(36, Math.floor(height / 2))
            color: (root.btnDim || !mouse.enabled) ? "#171C25"
                   : (root.btnPressed ? "#2F5E9E" : (root.isSelectedRoot ? "#254675" : "#212938"))
            border.color: (root.btnDim || !mouse.enabled) ? "#1AFFFFFF"
                          : (root.btnPressed ? "#90CAF9" : "#36FFFFFF")
            border.width: root.btnPressed ? 2 : 1
            Behavior on color { ColorAnimation { duration: 110 } }
        }
    }

    Text {
        id: text
        anchors.centerIn: rect
        font.family: DefineModel.FONT_CUBER
        font.pixelSize: 20
        color: "#F4F7FC"
        visible: (!clipText)
        width: (text.contentWidth > 200) ? 190 : text.contentWidth
        elide: (txtElide) ? Text.ElideRight : Text.ElideNone
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: mouse
        anchors.fill: rect
        onPressed: {
            btnPressed = true
            btnFocus = true
            buttonPressed()
        }
        onCanceled: btnPressed = false
        onExited: btnPressed = false
        onPressAndHold: {
            if (containsMouse) buttonPressedAndHold()
        }
        onReleased: {
            if (btnPressed) {
                btnPressed = false
                AppSystemPopupEngine.setBeepSound(true)
                buttonClicked()
            } else {
                buttonCanceled()
            }
            buttonRealeased()
        }
    }
}
EOF

  # 3. SystemPopup Material 3 Smooth Scale+Fade Open/Close (PopupItem.qml)
  cat > "$D/pop/PopupItem.qml" <<'EOF'
import QtQuick 2.2

Item {
    id: root
    function startClose() {
        if (AppSystemPopupEngine.isBTconnectionPopup(notiFromAppID, notiID, true)) {
            AppSystemPopupEngine.setIsDeletingBTConnectionPopup(notiID)
        }
        fadeOut.start()
    }
    function startOpen() {
        if (root.aniDuration > 0) root.scale = 0.96
        else root.scale = 1.0
        fadeIn.start()
    }
    Connections {
        target: AppSystemPopupEngine
        onScreenChanged: {
            if (fadeOut.running) { fadeOut.stop(); opacity = 0; scale = 1.0 }
            if (fadeIn.running) { fadeIn.stop(); opacity = 1; scale = 1.0 }
        }
    }
    signal closePopupFinish
    opacity: 0
    scale: 1.0
    property int aniDuration: notiID === 11260 ? 0 : 145

    ParallelAnimation {
        id: fadeIn
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: root.aniDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "scale"; to: 1.0; duration: root.aniDuration; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: fadeOut
        ParallelAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: Math.min(120, root.aniDuration); easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "scale"; to: 0.97; duration: Math.min(120, root.aniDuration); easing.type: Easing.InCubic }
        }
        ScriptAction { script: { root.scale = 1.0; closePopupFinish() } }
    }
}
EOF

  # 4. AssistantWindow Right Panel Material 3 Dark Surface
  for _awf in Screen_AppAW4G.qml Screen_AppAW.qml; do
    if [ -f "$AW_BASE/$_awf" ] && ! is_mnt "$AW_BASE/$_awf"; then
      awk '
        /QHMI_Image[[:space:]]*\{/ && !done_aw {
          in_aw=1
          print "    Rectangle {"
          print "        id: background"
          print "        x: 0; y: 0; z: 0"
          print "        width: 640; height: AWModel.fullMode ? 720 : 630"
          print "        color: \"#0D1118\""
          print "        Rectangle { x: 0; y: 0; width: 1; height: parent.height; color: \"#26FFFFFF\" }"
          print "    }"
          next
        }
        in_aw {
          if (/\}/) { in_aw=0; done_aw=1 }
          next
        }
        { print }
      ' "$AW_BASE/$_awf" > "$D/aw/$_awf"
    fi
  done

  # 5. Right-Side Next-Track / Now-Playing Slide-In Card (MediaWidget/qml_new_gui/qml_new2.0/common)
  cat > "$D/mw/QHMI_WidgetContainer_AW.qml" <<'EOF'
import MW.Def 1.0
import QtQuick 2.0
import QtGraphicalEffects 1.0
import MediaWidgetQMLConst 1.0
import "../../../Js/Translations.js" as STRING_SS

Item {
    id: root
    property bool fullSize: false
    property url imageSource: ""
    property bool isSearchFile: false
    property bool isCoverArt: false
    property bool isLastMediaSource: (MediaWidgetModelAW.scanning === MediaWidgetQMLConst.AW_SCANNING_MEDIA_NOT_AVAILABLE)
    property bool isCarPlay: false
    property bool isAndroidAuto: false
    property string modeName: ""
    property bool isIncommingCall: false
    property bool isShowCoverArt: true
    property string dayNightSuffixAW: MediaWidgetModelAW.dayNightSuffix
    property bool isNewGui: true
    property bool isGenesisGui: false
    property bool isSoundOfNature: false

    height: fullSize ? 720 : 630
    width: 640

    Item {
        id: item_BG
        height: fullSize ? 720 : 630
        width: 640

        Rectangle {
            id: bg
            anchors.fill: parent
            color: "#0C0F16"
        }

        Image {
            id: album_art
            source: isCoverArt ? imageSource : ""
            width: 640
            height: fullSize ? 720 : 630
            cache: false
            opacity: isCoverArt ? 0.32 : 0.0
            fillMode: Image.PreserveAspectCrop
            visible: !isLastMediaSource && !isSoundOfNature && isCoverArt
        }
    }

    GaussianBlur {
        id: cover_art_blur
        anchors.fill: item_BG
        source: !isSoundOfNature ? item_BG : ""
        radius: 32
        samples: 20
        deviation: 12
        visible: !isLastMediaSource && !isSoundOfNature && root.isCoverArt
    }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 8
        radius: 28
        color: "#C412161F"
        border.color: "#22FFFFFF"
        border.width: 1
    }

    Rectangle {
        visible: !isLastMediaSource && !isSoundOfNature && isShowCoverArt && isCoverArt
        anchors.centerIn: coverArtBox
        anchors.verticalCenterOffset: 8
        width: 242; height: 242; radius: 28
        color: "#77000000"
    }

    Item {
        id: coverArtBox
        width: 244; height: 244
        anchors {
            top: parent.top
            topMargin: {
                if ((MediaWidgetModelAW.disableFeature || MediaWidgetModelAW.isPhoneProjectionIsRunning || isLastMediaSource)) {
                    if (isIncommingCall) return fullSize ? 168 : 124
                    return fullSize ? 220 : 176
                }
                if (MediaWidgetModelAW.isAVOFF) return fullSize ? 216 : 152
                if (!MediaWidgetModelAW.isSSOSD && !MediaWidgetModelAW.disableFeature) return fullSize ? 168 : 124
                return fullSize ? 210 : 148
            }
            horizontalCenter: parent.horizontalCenter
        }
        visible: !isLastMediaSource && !isSoundOfNature && isShowCoverArt

        Image {
            id: cover_art
            anchors.fill: parent
            source: isLastMediaSource ? ("image://" + ImageProviderID + RESOURCE.split_bg_me_acc + dayNightSuffixAW) : imageSource
            fillMode: isCoverArt ? Image.PreserveAspectCrop : Image.PreserveAspectFit
            cache: false
            smooth: true
            visible: !isCoverArt
        }

        Rectangle {
            id: artMask
            anchors.fill: parent
            radius: 26
            color: "black"
            visible: false
        }

        OpacityMask {
            anchors.fill: parent
            source: cover_art
            maskSource: artMask
            visible: isCoverArt
        }

        Rectangle {
            anchors.fill: parent
            radius: 26
            color: "transparent"
            border.color: "#2EFFFFFF"
            border.width: 1
            visible: isCoverArt
        }
    }

    Image {
        id: shadow_effect_sound_nature
        source: "image://" + ImageProviderID + RESOURCE.split_bg_sound_shw + dayNightSuffixAW
        anchors {
            top: parent.top
            topMargin: fullSize ? 145 : 101
            horizontalCenter: parent.horizontalCenter
        }
        z: 100
        visible: isSoundOfNature && !isLastMediaSource
    }

    Image {
        id: coverArt_SoN
        source: imageSource
        anchors {
            top: parent.top
            topMargin: fullSize ? 228 : 184
            horizontalCenter: parent.horizontalCenter
        }
        z: 100
        visible: isSoundOfNature
    }

    Rectangle {
        visible: !isLastMediaSource && root.modeName !== ""
        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: fullSize ? 68 : 44
        height: 40; radius: 20
        width: Math.min(480, Math.max(140, pluginName.implicitWidth + 40))
        color: "#1EFFFFFF"
        border.color: "#28FFFFFF"
        border.width: 1

        Text {
            id: pluginName
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 440)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.modeName
            font.pixelSize: 21
            font.family: CONST.HKMC_FONT_B
            color: "#D8E2F0"
        }
    }

    Text {
        id: txt_reconnect_last_media_source
        text: STRING_SS.getTextAW("STR_PROJ_CM_LAST_MEDIA_CONNECT_PLAY_2LINE")
        width: 540
        font.pixelSize: 34
        font.family: CONST.HKMC_FONT_R
        elide: Text.ElideRight
        wrapMode: Text.WordWrap
        color: "#DCE4F0"
        lineHeightMode: Text.FixedHeight
        lineHeight: (lineCount > 1) ? 44 : 1
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        visible: isLastMediaSource
    }
}
EOF

  cat > "$D/mw/QHMI_PlayingProgressSP.qml" <<'EOF'
import QtQuick 2.0
import MW.Def 1.0

Item {
    id: root
    width: 640
    height: 28

    property int position: 0
    property int totalTime: 0
    property int roundCoef: 1000
    property bool isNotSupportVideo: false
    property string dayNightSuffixPlayingProgressSP: ""
    property bool isNewGuiPlayingProgressSP: false
    property bool isGenesisGui: false
    property int progressbar_width: 340
    property int progressbar_value: 0

    onPositionChanged: updatePosition(position)
    onTotalTimeChanged: { updatePosition(position); updateTotalTime() }

    function initialize() { updatePosition(position); updateTotalTime() }
    function updatePosition(pos) { moveCircle(pos); txt_position.text = convertTime(pos) }
    function updateTotalTime() { txt_total_time.text = convertTime(totalTime) }

    function convertTime(ms) {
        var t = Math.floor(ms / 1000)
        var delta = 1000 - (ms - t * 1000)
        if ((delta < 50) && (delta > 0)) t = t + 1
        var hour = Math.floor(t / 3600)
        var min = Math.floor((t % 3600) / 60)
        var sec = Math.floor(t % 60)
        var str = min + ":" + (sec < 10 ? "0" + sec : sec)
        if (hour > 0) str = hour + ":" + (min < 10 ? "0" + str : str)
        return str
    }

    function moveCircle(ms) {
        var distance = 0
        var roundPos = Math.floor(ms / roundCoef) * roundCoef
        var delta = 1000 - (ms - roundPos)
        if ((delta < 50) && (delta > 0)) roundPos = roundPos + 1000
        var roundTotal = Math.floor(totalTime / roundCoef) * roundCoef
        if (roundTotal > 0) {
            distance = Math.floor(roundPos * progressbar_width / roundTotal)
            if (distance > progressbar_width) distance = progressbar_width
            if (distance < 0) distance = 0
        }
        progressbar_value = distance
    }

    Rectangle {
        id: progress_background
        width: progressbar_width
        height: 8
        radius: 4
        color: "#2B3240"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -16

        Rectangle {
            id: progress_fill
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            radius: 4
            width: progressbar_value > 0 ? Math.max(8, progressbar_value) : 0
            color: "#EDF2FA"
            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
    }

    Text {
        id: txt_position
        text: convertTime(position)
        anchors.right: progress_background.left
        anchors.rightMargin: 16
        anchors.verticalCenter: progress_background.verticalCenter
        width: 112
        horizontalAlignment: Text.AlignRight
        font.family: CONST.HKMC_FONT_R
        font.pixelSize: 22
        color: "#9AA8BC"
        visible: !root.isNotSupportVideo
    }

    Text {
        id: txt_total_time
        text: convertTime(totalTime)
        anchors.left: progress_background.right
        anchors.leftMargin: 16
        anchors.verticalCenter: progress_background.verticalCenter
        width: 112
        horizontalAlignment: Text.AlignLeft
        font.family: CONST.HKMC_FONT_R
        font.pixelSize: 22
        color: "#9AA8BC"
        visible: !root.isNotSupportVideo
    }

    Component.onCompleted: initialize()
}
EOF

  if [ -f "$MW_BASE/QHMI_PlayingInfoSP.qml" ] && ! is_mnt "$MW_BASE/QHMI_PlayingInfoSP.qml"; then
    sed -e 's/text\.style:[[:space:]]*!isAdvanceMode ? Text\.Outline : Text\.Normal/text.style: Text.Normal/g' \
        -e 's/CONST\.GENERAL_COLOR_ALBUM_INFO/"#9AA8BC"/g' \
        "$MW_BASE/QHMI_PlayingInfoSP.qml" > "$D/mw/QHMI_PlayingInfoSP.qml"
  fi
}

do_on() {
  write_qml
  _pop_changed=0
  _aw_changed=0
  if [ -d "$POP_BASE" ]; then
    for _f in QVerticalButton.qml QHorizontalButton.qml PopupItem.qml; do
      if ! is_mnt "$POP_BASE/$_f" && bind_one "$D/pop/$_f" "$POP_BASE/$_f"; then
        _pop_changed=1
      fi
    done
  fi
  if [ -d "$AW_BASE" ]; then
    for _awf in Screen_AppAW4G.qml Screen_AppAW.qml; do
      if [ -s "$D/aw/$_awf" ] && ! is_mnt "$AW_BASE/$_awf" && bind_one "$D/aw/$_awf" "$AW_BASE/$_awf"; then
        _aw_changed=1
      fi
    done
  fi
  if [ -d "$MW_BASE" ]; then
    for _mwf in QHMI_WidgetContainer_AW.qml QHMI_PlayingProgressSP.qml QHMI_PlayingInfoSP.qml; do
      if [ -s "$D/mw/$_mwf" ] && ! is_mnt "$MW_BASE/$_mwf" && bind_one "$D/mw/$_mwf" "$MW_BASE/$_mwf"; then
        _aw_changed=1
      fi
    done
  fi
  if [ "$_pop_changed" = 1 ]; then
    reload_app NotificationManager
  fi
  if [ "$_aw_changed" = 1 ]; then
    reload_app AppAssistantWindow
  fi
  echo "material-ui: ON (Material 3 System Popups & Right-Side Next-Track Card; Welcome Screen & Top Bar 100% stock)" >>"$L"
}

do_off() {
  _pop_changed=0
  _aw_changed=0
  for _f in QVerticalButton.qml QHorizontalButton.qml PopupItem.qml; do
    unbind_one "$POP_BASE/$_f" && _pop_changed=1
  done
  for _awf in Screen_AppAW4G.qml Screen_AppAW.qml; do
    unbind_one "$AW_BASE/$_awf" && _aw_changed=1
  done
  for _mwf in QHMI_WidgetContainer_AW.qml QHMI_PlayingProgressSP.qml QHMI_PlayingInfoSP.qml; do
    unbind_one "$MW_BASE/$_mwf" && _aw_changed=1
  done
  if [ "$_pop_changed" = 1 ]; then
    reload_app NotificationManager
  fi
  if [ "$_aw_changed" = 1 ]; then
    reload_app AppAssistantWindow
  fi
  echo "material-ui: OFF (stock System Popups & Right-Side Media Card restored)" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_UI=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
