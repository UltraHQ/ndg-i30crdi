#!/bin/sh
# RAM-only Modular Material 3 Redesigns (each independently toggleable via Tweaks -> MATERIAL REDESIGNS):
#   call    (MATERIAL_CALL)    -> BluetoothHMI/qml/new2.0/Component/ (dark backdrop, pill call & popup buttons)
#   widgets (MATERIAL_WIDGETS) -> app/plugins/{ClockWidget,CallWidget} (Material You split-screen clock & call card)
#   media   (MATERIAL_MEDIA)   -> AppMediaPlayer/qml_new_gui/qml_new2.0/ (dark player backdrop, ripple buttons, sliders)
#   home    (MATERIAL_HOME)    -> AppHomeScreen/qml_new2.0/component/ (rounded Material 3 app tiles & submenu list pills)
#
# 100% RAM-only bind mounts (/tmp/.ndg_mat_ex -> /app/...). NEVER restarts AppStandbyClock or AppCamera.
L="${L:-/dev/null}"
D=/tmp/.ndg_mat_ex
MSTATE=/tmp/.ndg_mounts

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }
bind_one() {
  _s="$1"; _t="$2"
  [ -s "$_s" ] && [ -f "$_t" ] || return 0
  is_mnt "$_t" && return 0
  if mount --bind "$_s" "$_t" 2>>"$L"; then
    echo "$_t" >> "$MSTATE"
  fi
}
unbind_one() {
  _t="$1"
  _i=0
  while is_mnt "$_t" && [ "$_i" -lt 3 ]; do
    umount "$_t" 2>/dev/null || umount -l "$_t" 2>/dev/null
    _i=$((_i + 1))
  done
}

# ============================================================ 1. BLUETOOTH CALL & POPUPS (MATERIAL_CALL)
BT_BASE=/app/share/BluetoothHMI/qml/new2.0/Component

write_call() {
  mkdir -p "$D/call"

  cat > "$D/call/General_Background.qml" <<'EOF'
import QtQuick 2.4
Rectangle {
    id: idImgDefault
    y: -90
    width: idCodebook.is8InchLCD ? 1280 : 1920
    height: 720
    property url imgSource: ""
    gradient: Gradient {
        GradientStop { position: 0.0; color: "#0D131D" }
        GradientStop { position: 1.0; color: "#090C11" }
    }
}
EOF

  cat > "$D/call/General_PopupButton.qml" <<'EOF'
import QtQuick 2.4
import ENUM 1.0

General_Item {
    id: btn
    width: 0
    height: 82
    property url iconPath: ""
    property string btn_text: ""
    property url preImagePath: ""
    property bool pressed: false
    property bool selected: false
    property int fontSizeTextPopUpButton: systemInfo.bottom_button_fontsize
    signal btnClicked()

    onHardkeyHandle: {
        hardkeyHandleDone(false, e, data)
    }

    Rectangle {
        id: background
        anchors.fill: parent
        anchors.margins: 4
        radius: 26
        color: btn.disabled ? "#151922"
               : (btn.pressed ? "#27476E"
                  : ((btn.selected || btn.focused) ? "#1D3554" : "#1A2130"))
        border.color: btn.disabled ? "#1AFFFFFF"
                      : ((btn.pressed || btn.selected || btn.focused) ? "#64B5F6" : "#2EFFFFFF")
        border.width: (btn.pressed || btn.selected || btn.focused) ? 2 : 1
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    Text {
        id: btnText
        anchors.centerIn: parent
        text: btn_text
        font.pixelSize: fontSizeTextPopUpButton
        font.family: systemInfo.font_cuber
        font.bold: btn.selected || btn.focused
        color: btn.disabled ? "#5E6878" : "#F2F6FC"
        width: btn.width - 24
        elide: (contentWidth > width) ? Text.ElideRight : Text.ElideNone
        horizontalAlignment: Text.AlignHCenter
    }

    MouseArea {
        id: btnMouseArea
        anchors.fill: parent
        enabled: !btn.disabled
        onClicked: { if (btn.pressed) btnClicked() }
        onPressed: { btn.pressed = true }
        onReleased: { if (btn.pressed) idCodebook.sigSetBeepPlay() }
        onCanceled: { btn.pressed = false }
        onExited: { btn.pressed = false }
    }
}
EOF

  cat > "$D/call/General_IconTextButton.qml" <<'EOF'
import QtQuick 2.4

General_Item {
    id: btn
    width: 0
    height: systemInfo.title_bar_height
    property url iconPath: ""
    property string btn_text: ""
    property url preImagePath: ""
    property bool pressed: false
    property bool selected: false
    property int input_spacing: 18
    property bool isEndCall: String(iconPath).indexOf("end") >= 0
    property bool isAcceptCall: String(iconPath).indexOf("call_") >= 0
    signal btnClicked()

    function handleChangeFontSize() {
        btnText.font.pixelSize = 36
        btnText.lineHeight = 36
        if (btnText.lineCount >= 2) {
            btnText.font.pixelSize = 32
            btnText.lineHeight = 32
        }
    }

    Rectangle {
        id: background
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        radius: 28
        color: btn.disabled ? "#141820"
               : (btn.isEndCall ? (btn.pressed ? "#7A231D" : "#4D1B18")
                  : (btn.isAcceptCall ? (btn.pressed ? "#1E6638" : "#18462A")
                     : (btn.pressed ? "#27476E" : ((btn.selected || btn.focused) ? "#1E3858" : "#1A2232"))))
        border.color: btn.disabled ? "#18FFFFFF"
                      : (btn.isEndCall ? "#F06A5B"
                         : (btn.isAcceptCall ? "#5BD17A"
                            : ((btn.pressed || btn.selected || btn.focused) ? "#64B5F6" : "#30FFFFFF")))
        border.width: (btn.isEndCall || btn.isAcceptCall || btn.pressed || btn.selected || btn.focused) ? 2 : 1
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    Item {
        id: cont
        height: iconImg.height
        width: iconImg.width + input_spacing + ((btnText.contentWidth - (btn.width - 108)) > 0 ? (btn.width - 108) : btnText.contentWidth)
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter

        General_Image {
            id: iconImg
            anchors.verticalCenter: parent.verticalCenter
            imgSource: disabled ? iconPath + "d.png" : iconPath + "n.png"
            width: 56
            height: 56
        }

        Text {
            id: btnText
            text: ""
            anchors.left: iconImg.right
            anchors.leftMargin: input_spacing
            anchors.verticalCenter: parent.verticalCenter
            font.family: systemInfo.font_cuber
            font.bold: true
            color: disabled ? "#5E6878" : "#F4F7FC"
            width: (btn.width - 108)
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            lineHeightMode: Text.FixedHeight
            onTextChanged: handleChangeFontSize()
            onWidthChanged: handleChangeFontSize()
            Component.onCompleted: {
                btnText.text = Qt.binding(function() { return btn_text })
                handleChangeFontSize()
            }
        }
    }

    MouseArea {
        id: btnMouseArea
        anchors.fill: parent
        enabled: !btn.disabled
        onClicked: { if (btnMouseArea.enabled && btn.pressed) btnClicked() }
        onPressed: { btn.pressed = true }
        onReleased: { if (btn.pressed) idCodebook.sigSetBeepPlay() }
        onCanceled: { btn.pressed = false }
        onExited: { btn.pressed = false }
    }
}
EOF
}

do_call() {
  if [ "$1" = "on" ]; then
    [ -d "$BT_BASE" ] || return 0
    write_call
    bind_one "$D/call/General_Background.qml" "$BT_BASE/General_Background.qml"
    bind_one "$D/call/General_PopupButton.qml" "$BT_BASE/General_PopupButton.qml"
    bind_one "$D/call/General_IconTextButton.qml" "$BT_BASE/General_IconTextButton.qml"
    echo "material-extras: CALL ON" >>"$L"
  else
    unbind_one "$BT_BASE/General_Background.qml"
    unbind_one "$BT_BASE/General_PopupButton.qml"
    unbind_one "$BT_BASE/General_IconTextButton.qml"
    echo "material-extras: CALL OFF" >>"$L"
  fi
}

# ============================================================ 2. SPLIT-SCREEN WIDGETS (MATERIAL_WIDGETS)
CLK_W=/app/plugins/ClockWidget/qml/QHMI_ClockWidget_ScreenMain_AW_Digital.qml
CALL_W=/app/plugins/CallWidget/qml/QHMI_PhoneBG.qml

write_widgets() {
  mkdir -p "$D/widgets"

  cat > "$D/widgets/QHMI_ClockWidget_ScreenMain_AW_Digital.qml" <<'EOF'
import QtQuick 2.0
import ClockWidget_Enums 1.0

QHMI_ClockWidget_Common {
    id: root
    property int lang: ClockWidgetModelAW.language
    property int region: ClockWidgetModelAW.region
    property int buyer: ClockWidgetModelAW.buyer
    property int themType: ClockWidgetModelAW.guiThemeType
    property bool isTimeValid: ClockWidgetModelAW.timeValid
    property string hrStr: "--"
    property string minStr: "--"
    property string ampmStr: ""
    property string dateStr: ""

    onIsTimeValidChanged: { if (!isTimeValid) updateTime() }
    width: 640
    height: ClockWidgetModelAW.fullSize ? 720 : 630

    Rectangle {
        anchors.fill: parent
        anchors.margins: 18
        radius: 28
        color: "#E8111620"
        border.color: "#2BFFFFFF"
        border.width: 1

        Column {
            anchors.centerIn: parent
            spacing: 22

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Text {
                    text: root.hrStr
                    color: "#F4F7FC"
                    font.pixelSize: 132
                    font.family: "ClockWidget_FONT_R_NORMAL"
                    font.bold: true
                }
                Text {
                    text: (ClockWidgetModelAW.language == ClockWidget_Enums.E_LANGUAGE_FN) ? "." : ":"
                    color: "#64B5F6"
                    font.pixelSize: 128
                    font.family: "ClockWidget_FONT_R_NORMAL"
                    font.bold: true
                }
                Text {
                    text: root.minStr
                    color: "#F4F7FC"
                    font.pixelSize: 132
                    font.family: "ClockWidget_FONT_R_NORMAL"
                    font.bold: true
                }
                Text {
                    visible: root.ampmStr !== ""
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 22
                    text: root.ampmStr
                    color: "#90CAF9"
                    font.pixelSize: 34
                    font.family: "ClockWidget_FONT_R_NORMAL"
                    font.bold: true
                }
            }

            Rectangle {
                visible: root.isTimeValid && root.dateStr !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                height: 50
                width: Math.max(210, dtTxt.implicitWidth + 44)
                radius: 25
                color: "#2264B5F6"
                border.color: "#4464B5F6"
                border.width: 1
                Text {
                    id: dtTxt
                    anchors.centerIn: parent
                    text: root.dateStr
                    color: "#DCE8F8"
                    font.pixelSize: 28
                    font.family: "ClockWidget_FONT_R_NORMAL"
                    font.bold: true
                }
            }
        }
    }

    Component.onCompleted: updateTime()
    Connections {
        target: ClockWidgetModelAW
        onTimeChanged: updateTime()
    }

    function updateTime() {
        var crtMinute = ClockWidgetModelAW.time[1]
        var crtHour   = ClockWidgetModelAW.time[2]
        var day       = ClockWidgetModelAW.time[3]
        var month     = ClockWidgetModelAW.time[4]
        var year      = ClockWidgetModelAW.time[5]
        if (!isTimeValid) {
            root.hrStr = "--"; root.minStr = "--"; root.ampmStr = ""; root.dateStr = ""
            return
        }
        var dd = day < 10 ? "0" + day : String(day)
        var mm = month < 10 ? "0" + month : String(month)
        root.dateStr = dd + "." + mm + "." + year
        if (ClockWidgetModelAW.isTimeFormat12) {
            root.ampmStr = crtHour < 12 ? "AM" : "PM"
            if (crtHour === 0) crtHour = 12
            else if (crtHour > 12) crtHour -= 12
            root.hrStr = String(crtHour)
        } else {
            root.ampmStr = ""
            root.hrStr = crtHour < 10 ? "0" + crtHour : String(crtHour)
        }
        root.minStr = crtMinute < 10 ? "0" + crtMinute : String(crtMinute)
    }
}
EOF

  cat > "$D/widgets/QHMI_PhoneBG.qml" <<'EOF'
import QtQuick 2.0
import QtGraphicalEffects 1.0

Item {
    id: backgound
    width: defs.guiThemeType === defs.mP_GUI_THEME_ECO3 ? parent.width - 2 : parent.width
    height: defs.guiThemeType === defs.mP_GUI_THEME_ECO3 ? parent.height - 2 : parent.height
    property string bgPath: ""

    Rectangle {
        anchors.fill: parent
        anchors.margins: 10
        radius: 26
        color: "#EC111722"
        border.color: "#2E64B5F6"
        border.width: 1
        clip: true

        Item {
            id: item_BG
            anchors.fill: parent
            Image {
                id: idProfile_bg
                source: backgound.bgPath
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                cache: false
                opacity: 0.16
                smooth: true
            }
        }

        GaussianBlur {
            id: profile_blur
            anchors.fill: item_BG
            source: item_BG
            radius: 24
            samples: 16
            deviation: 8
            visible: backgound.bgPath !== ""
        }
    }
}
EOF
}

do_widgets() {
  if [ "$1" = "on" ]; then
    write_widgets
    bind_one "$D/widgets/QHMI_ClockWidget_ScreenMain_AW_Digital.qml" "$CLK_W"
    bind_one "$D/widgets/QHMI_PhoneBG.qml" "$CALL_W"
    echo "material-extras: WIDGETS ON" >>"$L"
  else
    unbind_one "$CLK_W"
    unbind_one "$CALL_W"
    echo "material-extras: WIDGETS OFF" >>"$L"
  fi
}

# ============================================================ 3. MEDIA / RADIO / BT PLAYER (MATERIAL_MEDIA)
MP_BASE=/app/share/AppMediaPlayer/qml_new_gui/qml_new2.0

write_media() {
  mkdir -p "$D/media"

  cat > "$D/media/QHMI_MainBackground.qml" <<'EOF'
import MP.Def 1.0
import QtQuick 2.0
import QtGraphicalEffects 1.0

Item {
    id: root
    property bool isCoverArt: false
    property url coverArtUrl: ""
    property real bgOpacity: 0
    property bool isWideScreen: false

    width: SCREEN_SIZE
    height: CONST.SCREEN_HEIGHT

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0F1520" }
            GradientStop { position: 1.0; color: "#090C12" }
        }
    }

    Item {
        id: item_BG
        width: SCREEN_SIZE
        height: CONST.SCREEN_HEIGHT
        visible: root.isCoverArt
        Image {
            id: bg_player
            anchors.top: parent.top
            anchors.topMargin: 90
            width: root.isWideScreen ? SCREEN_SIZE : CONST.SCREEN_WIDTH
            height: 630
            fillMode: Image.PreserveAspectCrop
            opacity: Math.min(0.32, root.bgOpacity > 0 ? root.bgOpacity : 0.28)
            cache: false
            source: coverArtUrl
        }
    }

    GaussianBlur {
        id: bg_player_blur
        visible: root.isCoverArt
        anchors.fill: item_BG
        source: item_BG
        radius: 32
        samples: 20
        deviation: 12
    }

    Rectangle {
        anchors.fill: parent
        visible: root.isCoverArt
        color: "#660B0E14"
    }
}
EOF

  cat > "$D/media/QHMI_ButtonHorizontalMusic.qml" <<'EOF'
import MP.Def 1.0
import QtQuick 2.0
import HMIEVENTS 1.0
import QmlMPConst 1.0

Item {
    id: root
    height: 86
    property int type: RESOURCE.btn_normal
    property int index: 0
    property real bgOpacity: 1
    property bool enableBtn: true
    property bool isPressing: false
    property bool isBeepPlay: true
    property bool isNoBackground: false

    signal pressedBtn()
    signal releasedBtn()
    signal clickedBtn()
    signal canceledBtn()
    signal exitedBtn()
    signal pressAndHoldBtn()

    Rectangle {
        id: btn_bg
        anchors.fill: parent
        anchors.margins: 4
        radius: 26
        visible: !isNoBackground
        color: !enableBtn ? "#10141C" : (isPressing ? "#3664B5F6" : "#14FFFFFF")
        border.color: isPressing ? "#64B5F6" : "#22FFFFFF"
        border.width: isPressing ? 2 : 1
        opacity: bgOpacity
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    MouseArea {
        id: eventMouse
        anchors.fill: parent
        property bool isExited: false
        onPressed: {
            if (enableBtn) {
                isExited = false
                idTimerPressed.start()
                isPressing = true
                pressedBtn()
            }
        }
        onReleased: {
            idTimerPressed.stop()
            if (enableBtn && !isExited) {
                MMUSController.mmusSetBeepPlay(isBeepPlay)
                isBeepPlay = true
                releasedBtn()
                isPressing = false
            }
        }
        onClicked: {
            if (!isExited && enableBtn) {
                clickedBtn()
                isPressing = false
            }
        }
        onCanceled: { if (enableBtn && isPressing) { canceledBtn(); isPressing = false } }
        onExited: { isExited = true; if (enableBtn && root.isPressing) { exitedBtn(); isPressing = false } }
    }

    function getBeepByType() {
        switch (type) {
        case RESOURCE.btn_media_rew:
        case RESOURCE.btn_media_for:
        case RESOURCE.btn_video_rew:
        case RESOURCE.btn_video_for:
            return false
        default:
            return true
        }
    }

    Timer {
        id: idTimerPressed
        interval: 800; repeat: false; running: false
        onTriggered: { if (enableBtn && isPressing) { isBeepPlay = getBeepByType(); pressAndHoldBtn() } }
    }
}
EOF
}

do_media() {
  if [ "$1" = "on" ]; then
    [ -d "$MP_BASE" ] || return 0
    write_media
    bind_one "$D/media/QHMI_MainBackground.qml" "$MP_BASE/components/qhmi_content/QHMI_MainBackground.qml"
    bind_one "$D/media/QHMI_ButtonHorizontalMusic.qml" "$MP_BASE/components/common/QHMI_ButtonHorizontalMusic.qml"
    echo "material-extras: MEDIA ON" >>"$L"
  else
    unbind_one "$MP_BASE/components/qhmi_content/QHMI_MainBackground.qml"
    unbind_one "$MP_BASE/components/common/QHMI_ButtonHorizontalMusic.qml"
    echo "material-extras: MEDIA OFF" >>"$L"
  fi
}

# ============================================================ 4. HOME SCREEN TILES & SUBMENU LISTS (MATERIAL_HOME)
HS_COMP=/app/share/AppHomeScreen/qml_new2.0/component

write_home() {
  mkdir -p "$D/home"

  cat > "$D/home/QMenuItemAllowEmptyComp.qml" <<'EOF'
import QtQuick 2.0
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Item {
    function getHorizontalCenterOffset() {
        if (customizeState && !isWideScreen) {
            if (currentPageIndex == 1) return 4
            if (currentPageIndex == 2) return 8
        }
        return 0
    }

    Rectangle {
        id: matTile
        visible: !isDummy && !isEmptyItem
        anchors.fill: parent
        anchors.margins: 8
        radius: 26
        scale: icoPressed && (!icoDim && !isUnsupported) ? 0.96 : 1.0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#D41E2738" }
            GradientStop { position: 1.0; color: "#C2111620" }
        }
        border.color: icoPressed && (!icoDim && !isUnsupported) ? "#64B5F6" : "#2AFFFFFF"
        border.width: icoPressed && (!icoDim && !isUnsupported) ? 2 : 1
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "#3864B5F6"
            opacity: icoPressed && (!icoDim && !isUnsupported) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
    }

    Q_ThemeImage {
        id: imageItemN
        anchors.top: parent.top
        anchors.topMargin: Math.max(18, iconTopMargin - (menuLabel.lineCount > 1 ? 18 : 6))
        anchors.horizontalCenter: parent.horizontalCenter
        visible: (!icoDim && !isUnsupported) && !isDummy && !isEmptyItem
        themeSource: iconSource[0]
        scale: dragging && (selectedItemId == itemID) ? 1.2 : (icoPressed && (!icoDim && !isUnsupported) ? 0.96 : 1.0)
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    Q_ThemeImage {
        id: imageItemD
        visible: (isUnsupported || icoDim) && !isDummy && !isEmptyItem
        anchors.fill: imageItemN
        themeSource: iconSource[3]
        scale: dragging && (selectedItemId == itemID) ? 1.2 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    QText {
        id: menuLabel
        visible: !isDummy && !isEmptyItem && labelVisible
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 24
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: (icoDim || isUnsupported) ? HomeThemeHelper.disableTextColor : textNormalColor
        font.pixelSize: fontSize
        font.bold: fontBold
        lineHeightMode: Text.FixedHeight
        lineHeight: lineCount > 1 ? Math.max(28, fontLineHeight - 5) : fontLineHeight
        wrapMode: Text.Wrap
        anchors.verticalCenter: imageItemN.bottom
        anchors.verticalCenterOffset: !customizeMode ? ((lineCount > 1 ? 26 : 36) + ((lineCount - 1) * (lineCount > 1 ? 30 : 39)) / 2) : 23 + ((lineCount - 1) * 33) / 2
        text: TranslationsModel.getDefineLocalize(label) + AppHomeModel.textUpdate
        scale: icoPressed && (!icoDim && !isUnsupported) ? 0.96 : 1.0
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        Behavior on font.pixelSize { NumberAnimation { duration: 100 } }
        Behavior on width { NumberAnimation { duration: 100 } }
    }
}
EOF

  cat > "$D/home/QMenuItemNoDragComp.qml" <<'EOF'
import QtQuick 2.0
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Item {
    property bool fontBold: false
    property int fontLineHeight: 39
    property bool labelVisible: true
    property int iconTopMargin: 51
    property var iconSource: [imgPath + iconN, imgPath + iconP, imgPath + iconF, imgPath + iconD]
    property bool icoPressed: mouseArea.pressed && mouseArea.containsMouse && firstPress
    property bool icoFocus: false
    property bool icoDim: tonedown
    property bool isDummy: isdummy
    property string textNormalColor: HomeThemeHelper.normalTextColor
    property int labelLines: (idDisplayText.item && idDisplayText.item.lineCount) ? idDisplayText.item.lineCount : 1

    Rectangle {
        visible: !isDummy && !isEmptyItem
        anchors.fill: parent
        anchors.margins: 8
        radius: 26
        scale: icoPressed && !icoDim ? 0.96 : 1.0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#D41E2738" }
            GradientStop { position: 1.0; color: "#C2111620" }
        }
        border.color: icoPressed && !icoDim ? "#64B5F6" : "#2AFFFFFF"
        border.width: icoPressed && !icoDim ? 2 : 1
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "#3864B5F6"
            opacity: icoPressed && !icoDim ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
    }

    Loader {
        id: idDisplayIcon
        anchors.top: parent.top
        anchors.topMargin: Math.max(18, iconTopMargin - (labelLines > 1 ? 18 : 6))
        anchors.horizontalCenter: parent.horizontalCenter
        scale: icoPressed && !icoDim ? 0.96 : 1.0
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        source: icoDim && !isDummy && !isEmptyItem ? "QMenuItemNoDragImageDComp.qml" : !icoDim && !isDummy && !isEmptyItem ? "QMenuItemNoDragImageNComp.qml" : ""
    }

    Loader {
        id: idDisplayText
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: idDisplayIcon.bottom
        width: parent.width - 24
        scale: icoPressed && !icoDim ? 0.96 : 1.0
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        sourceComponent: !isDummy && !isEmptyItem && labelVisible ? menuLabel : undefined
    }

    Component {
        id: menuLabel
        QText {
            id: itemText
            visible: !isDummy && !isEmptyItem && labelVisible
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: icoDim ? HomeThemeHelper.disableTextColor : textNormalColor
            font.pixelSize: fontSize
            font.bold: fontBold
            lineHeightMode: Text.FixedHeight
            lineHeight: lineCount > 1 ? Math.max(28, fontLineHeight - 5) : fontLineHeight
            wrapMode: Text.Wrap
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: (lineCount > 1 ? 26 : 36) + ((lineCount - 1) * (lineCount > 1 ? 30 : 39)) / 2
            text: TranslationsModel.getDefineLocalize(label) + AppHomeModel.textUpdate
            Component.onCompleted: {
                if (itemText.lineCount > 2) {
                    itemText.font.pixelSize = 27
                    itemText.anchors.verticalCenterOffset = (26 + ((lineCount - 1) * 26) / 2)
                }
            }
        }
    }
}
EOF

  cat > "$D/home/Q_HomeSubListDelegate.qml" <<'EOF'
import QtQuick 2.0
import "common"
import AppHome_Enum 1.0

QButton {
    id: root
    width: 1238
    height: 112
    usingBeepSound: true
    property int icoX: 0
    property alias labelItem: text
    property alias themeSource: icon.source

    property var colorSelectedFocus: (AppHomeModel.vehicleVariant === AppHome_Enum.E_VEHICLE_SK3) ? defineModel.ColorBrightGray    : defineModel.ColorBrightGray
    property var colorSelected:      (AppHomeModel.vehicleVariant === AppHome_Enum.E_VEHICLE_SK3) ? defineModel.TextColorSelected : defineModel.ColorBrightGray
    property var colorNormal:        (AppHomeModel.vehicleVariant === AppHome_Enum.E_VEHICLE_SK3) ? defineModel.TextColorNormal   : defineModel.ColorSubTextGray

    icons: ["", "", "", ""]

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 6
        anchors.bottomMargin: 6
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        radius: 20
        color: root.forceFocus ? "#223D5E" : "#CC151B26"
        border.color: root.forceFocus ? "#64B5F6" : "#22FFFFFF"
        border.width: root.forceFocus ? 2 : 1
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    Item {
        width: 661
        height: 98
        x: icoX + 12
        anchors.verticalCenter: parent.verticalCenter
        Q_ThemeImage {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 0
        }
        QText {
            id: text
            anchors.left: parent.left
            anchors.leftMargin: icon.width + 8
            anchors.verticalCenter: parent.verticalCenter
            maximumLineCount: 1
            font.pixelSize: 34
            font.bold: root.forceFocus
        }
    }
}
EOF
}

do_home() {
  if [ "$1" = "on" ]; then
    [ -d "$HS_COMP" ] || return 0
    write_home
    bind_one "$D/home/QMenuItemAllowEmptyComp.qml" "$HS_COMP/QMenuItemAllowEmptyComp.qml"
    bind_one "$D/home/QMenuItemNoDragComp.qml" "$HS_COMP/QMenuItemNoDragComp.qml"
    bind_one "$D/home/Q_HomeSubListDelegate.qml" "$HS_COMP/Q_HomeSubListDelegate.qml"
    echo "material-extras: HOME ON" >>"$L"
  else
    unbind_one "$HS_COMP/QMenuItemAllowEmptyComp.qml"
    unbind_one "$HS_COMP/QMenuItemNoDragComp.qml"
    unbind_one "$HS_COMP/Q_HomeSubListDelegate.qml"
    echo "material-extras: HOME OFF" >>"$L"
  fi
}

get_cfg() {
  _v=$(sed -n "s/^$1=\([01]\)$/\1/p" /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
  echo "${_v:-1}"
}

case "${1:-apply}" in
  call)    do_call    "${2:-on}" ;;
  widgets) do_widgets "${2:-on}" ;;
  media)   do_media   "${2:-on}" ;;
  home)    do_home    "${2:-on}" ;;
  apply|*)
    [ "$(get_cfg MATERIAL_CALL)" = "1" ]    && do_call on    || do_call off
    [ "$(get_cfg MATERIAL_WIDGETS)" = "1" ] && do_widgets on || do_widgets off
    [ "$(get_cfg MATERIAL_MEDIA)" = "1" ]   && do_media on   || do_media off
    [ "$(get_cfg MATERIAL_HOME)" = "1" ]    && do_home on    || do_home off
    ;;
esac
