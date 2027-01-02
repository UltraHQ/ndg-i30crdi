#!/bin/sh
# RAM-only Modular Material 3 Redesigns (each independently toggleable via Tweaks -> MATERIAL REDESIGNS):
#   call    (MATERIAL_CALL)    -> BluetoothHMI/qml/new2.0/Component/ (dark backdrop, pill call & popup buttons)
#   widgets (MATERIAL_WIDGETS) -> app/plugins/{ClockWidget,CallWidget} (Material You split-screen clock & call card)
#   media    (MATERIAL_MEDIA)    -> AppMediaPlayer/qml_new_gui/qml_new2.0/ (dark player backdrop, ripple buttons, sliders)
#   home     (MATERIAL_HOME)     -> AppHomeScreen/qml_new2.0/component/ (rounded Material 3 app tiles & submenu list pills)
#   homemain (MATERIAL_HOMEMAIN) -> AppHomeScreen/qml_new2.0/HomeScreen/Screen_HomeScreen_Widget_Advanced.qml + Songbalken bars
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

# ============================================================ 5. LEFT HOME SCREEN: CLOCK + SONGBALKEN + MAP GRADIENT (MATERIAL_HOMEMAIN)
HS_HOME=/app/share/AppHomeScreen/qml_new2.0/HomeScreen
MW_ADV=/app/plugins/MediaWidget/qml_new_gui/qml_new2.0/common
BT_ADV=/app/plugins/BTAudioWidget/qml
RAD_ADV=/app/plugins/RadioWidget/qml

write_homemain() {
  mkdir -p "$D/homemain"

  cat > "$D/homemain/Screen_HomeScreen_Widget_Advanced.qml" <<'EOF'
import QtQuick 2.0
import "../component"
import "../component/common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0
import QtGraphicalEffects 1.0

Item {
    id: itemPage0
    width: AppHomeModel.isWideScr ? DEVICE_WIDTH : ConstantModel.SCREEN_WIDTH
    height: DEVICE_HEIGHT
    property bool _isWideScr: AppHomeModel.isWideScr
    property bool isNotSupportWeather: (AppHomeModel.region === AppHome_Enum.E_CountryVariantAustralia && !AppHomeModel.teleVariantFlg) || (AppHomeModel.teleVariantFlg && !(AppHomeModel.WISService && (AppHomeModel.provStatus_valet === 2 || AppHomeModel.provStatus_valet === 3 || AppHomeModel.provStatus_valet === 4)))
    property bool oilOk: false
    property real oilTempC: 0.0
    property bool ambOk: false
    property real ambTempC: 99.0
    property int canRainLvl: 0
    property int canFogMask: 0
    property int canSlipLvl: 0
    property int dpfStat: 0
    property bool dpfRegenUds: false
    property bool lowFuelWarn: false
    property int gasDteKm: 0
    property bool tpmsAlert: false
    property string tpmsMinTxt: ""
    property int doorMask: 0
    property bool low12vAlert: false
    property string low12vTxt: ""
    property int wxWet: 0
    property bool wxSnow: false
    property bool wxFog: false
    property int pollTick: 0
    signal setButtonWidgetActive(bool value)

    function getAMPMText() {
        if (AppHomeModel.timeValid && AppHomeModel.isTimeFormat12) {
            return (AppHomeModel.CurrentTimeHour < 12) ? "AM" : "PM"
        }
        return ""
    }

    function getHourTime() {
        if (!AppHomeModel.timeValid) return "--"
        if (!AppHomeModel.isTimeFormat12) {
            return (AppHomeModel.CurrentTimeHour < 10)
                   ? ("0" + AppHomeModel.CurrentTimeHour.toString())
                   : AppHomeModel.CurrentTimeHour.toString()
        }
        if (AppHomeModel.CurrentTimeHour > 12) return (AppHomeModel.CurrentTimeHour - 12).toString()
        if (AppHomeModel.CurrentTimeHour === 0) return "12"
        return AppHomeModel.CurrentTimeHour.toString()
    }

    function getMinuteTime() {
        if (!AppHomeModel.timeValid) return "--"
        return (AppHomeModel.CurrentTimeMin < 10)
               ? ("0" + AppHomeModel.CurrentTimeMin.toString())
               : AppHomeModel.CurrentTimeMin.toString()
    }

    function getTimeSplit() {
        return (AppHomeModel.language == AppHome_Enum.E_LANGUAGE_FN) ? "." : ":"
    }

    function readLiveWeather() {
        var ic = ""
        try {
            if (load.status === Loader.Ready && load.item) {
                if (load.item.img_ic_weather) {
                    ic = String(load.item.img_ic_weather)
                } else if (load.item.children) {
                    for (var k = 0; k < load.item.children.length; k++) {
                        var ch = load.item.children[k]
                        if (ch && ch.item && ch.item.img_ic_weather) {
                            ic = String(ch.item.img_ic_weather)
                            break
                        }
                    }
                }
            }
        } catch (e) {}
        if (!ic) {
            itemPage0.wxWet = 0
            itemPage0.wxSnow = false
            itemPage0.wxFog = false
            return
        }
        var s = ic.toLowerCase()
        var m = s.match(/weather_(?:day|night)_(\d+)\.png/)
        var code = m ? parseInt(m[1], 10) : 0
        var wet = 0
        var snow = false
        var fog = false
        if (code > 0) {
            // Bluelink 1..40 icon table (libWeatherWidget.so + CcsWeatherWidget Images.qml):
            // 07..12 showers, 15..17 rain, 23..25 snow, 26..28 rain+snow, 31..33 snow+rain, 36..38 sleet, 39 thunderstorm, 40 fog/mist
            if (code === 39) wet = 2
            else if ((code >= 7 && code <= 12) || (code >= 15 && code <= 17) || (code >= 26 && code <= 28) || (code >= 31 && code <= 33) || (code >= 36 && code <= 38)) wet = 1
            if ((code >= 23 && code <= 28) || (code >= 31 && code <= 38)) snow = true
            if (code === 40) fog = true
        } else {
            if (s.indexOf("heavyrain") !== -1 || s.indexOf("thunder") !== -1 || s.indexOf("hail") !== -1 || s.indexOf("tornado") !== -1) wet = 2
            else if (s.indexOf("rain") !== -1 || s.indexOf("shower") !== -1 || s.indexOf("sleet") !== -1) wet = 1
            if (s.indexOf("snow") !== -1 || s.indexOf("ice") !== -1 || s.indexOf("sleet") !== -1) snow = true
            if (s.indexOf("fog") !== -1 || s.indexOf("mist") !== -1 || s.indexOf("haze") !== -1 || s.indexOf("smoke") !== -1 || s.indexOf("dust") !== -1) fog = true
        }
        itemPage0.wxWet = wet
        itemPage0.wxSnow = snow
        itemPage0.wxFog = fog
    }

    function pollUdsRegen() {
        try {
            var u = new XMLHttpRequest()
            u.onreadystatechange = function() {
                if (u.readyState !== XMLHttpRequest.DONE) return
                var ut = u.responseText || ""
                if (!ut) { itemPage0.dpfRegenUds = false; return }
                var uj = JSON.parse(ut)
                itemPage0.dpfRegenUds = !!(uj && uj.ok === 1 && uj.ecm_ok === 1 && Number(uj.regen_act) === 1)
            }
            u.open("GET", "file:///tmp/.ndg_uds.json", true)
            u.send()
        } catch (e) {}
    }

    function pollOilChip() {
        itemPage0.readLiveWeather()
        itemPage0.pollTick = (itemPage0.pollTick + 1) % 3
        if (itemPage0.pollTick === 0) itemPage0.pollUdsRegen()
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState !== XMLHttpRequest.DONE) return
                var txt = x.responseText || ""
                if (!txt) { itemPage0.oilOk = false; return }
                var j = JSON.parse(txt)
                if (!j) return
                if (j.OIL_C_OK === 1 && j.OIL_C !== undefined && !isNaN(j.OIL_C)) {
                    itemPage0.oilTempC = Number(j.OIL_C)
                    itemPage0.oilOk = true
                } else {
                    itemPage0.oilOk = false
                }
                if (j.AMB_OK === 1 && j.AMB !== undefined && !isNaN(j.AMB)) {
                    itemPage0.ambTempC = Number(j.AMB)
                    itemPage0.ambOk = true
                } else {
                    itemPage0.ambOk = false
                }
                itemPage0.canRainLvl = (j.RAIN_ACT_OK === 1 && !isNaN(j.RAIN_ACT)) ? Number(j.RAIN_ACT) : 0
                itemPage0.canFogMask = (j.FOG_ACT_OK === 1 && !isNaN(j.FOG_ACT)) ? Number(j.FOG_ACT) : 0
                itemPage0.canSlipLvl = (j.SLIP_ACT_OK === 1 && !isNaN(j.SLIP_ACT)) ? Number(j.SLIP_ACT) : 0
                itemPage0.dpfStat = (j.DPF_STAT_OK === 1 && !isNaN(j.DPF_STAT)) ? Number(j.DPF_STAT) : 0
                itemPage0.lowFuelWarn = (j.LOW_FUEL_OK === 1 && Number(j.LOW_FUEL) > 0)
                itemPage0.gasDteKm = (j.GAS_DTE_OK === 1 && j.GAS_DTE > 0) ? Math.round(Number(j.GAS_DTE)) : ((j.DTE1_OK === 1 && j.DTE1 > 0 && j.DTE1 < 1020) ? Math.round(Number(j.DTE1)) : 0)
                itemPage0.doorMask = (j.DOOR_MASK_OK === 1 && !isNaN(j.DOOR_MASK)) ? Number(j.DOOR_MASK) : 0

                // TPMS low-pressure check (can1:0x593)
                var tw = (j.TPMS_WARN_OK === 1 && Number(j.TPMS_WARN) > 0)
                var tunit = (j.TPMS_UNIT_OK === 1) ? Number(j.TPMS_UNIT) : 0
                var rawMin = 9999
                var keys = ["TPMS_FL", "TPMS_FR", "TPMS_RL", "TPMS_RR"]
                for (var ti = 0; ti < 4; ti++) {
                    var tk = keys[ti]
                    if (j[tk + "_OK"] === 1 && j[tk] > 0 && j[tk] < rawMin) rawMin = Number(j[tk])
                }
                if (rawMin < 9999) {
                    // Hyundai TPMS11: unit 0/2 = psi (1.0/LSB or 0.2 bar); raw ~32..38 on i30 = PSI -> bar = psi * 0.0689476
                    var bar = (tunit === 1) ? (rawMin * 0.025) : ((tunit === 2) ? (rawMin * 0.1) : (rawMin * 0.0689476))
                    if (bar > 0.5 && bar < 1.92) {
                        itemPage0.tpmsAlert = true
                        itemPage0.tpmsMinTxt = bar.toFixed(1) + " bar"
                    } else {
                        itemPage0.tpmsAlert = tw
                        itemPage0.tpmsMinTxt = (tw && bar > 0.5 && bar < 4.5) ? (bar.toFixed(1) + " bar") : ""
                    }
                } else {
                    itemPage0.tpmsAlert = tw
                    itemPage0.tpmsMinTxt = ""
                }

                // 12V battery weak warning (only when engine off / not cranking so alternator transients never false-trigger)
                var rpm = (j.RPM_OK === 1 && !isNaN(j.RPM)) ? Number(j.RPM) : 0
                var vb = (j.VB_12V_OK === 1 && j.VB_12V > 5.0) ? Number(j.VB_12V) : 0
                var vsoc = (j.V12SOC_OK === 1 && j.V12SOC > 0) ? Number(j.V12SOC) : 100
                if (rpm < 350 && vb > 8.0 && vb < 11.85) {
                    itemPage0.low12vAlert = true
                    itemPage0.low12vTxt = vb.toFixed(1) + " V"
                } else if (vsoc > 0 && vsoc <= 45) {
                    itemPage0.low12vAlert = true
                    itemPage0.low12vTxt = Math.round(vsoc) + " %"
                } else {
                    itemPage0.low12vAlert = false
                    itemPage0.low12vTxt = ""
                }
            }
            x.open("GET", "file:///tmp/.ndg_can.json", true)
            x.send()
        } catch (e) {}
    }

    Timer {
        interval: 1500
        running: itemPage0.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: itemPage0.pollOilChip()
    }

    // Full-bleed Material 3 dark obsidian base (visible everywhere when map is unavailable)
    Rectangle {
        id: home_nomap_bg
        anchors.fill: parent
        color: "#0A0E16"
    }

    // Right: Live interactive Navigation Map (100% stock Loader + tap-to-open Map)
    Item {
        id: content
        anchors.right: parent.right
        width: AppHomeModel.isWideScr ? 836 : 560
        height: 720
        Loader {
            id: loadMap
            anchors.fill: parent
            sourceComponent: AppHomeModel.naviWidget[0] !== undefined ? AppHomeModel.naviWidget[0].sourceInput : null
            visible: AppHomeModel.isNaviBinExist && AppHomeModel.isNaviAvailable && AppHomeModel.isNaviBootCompleted && AppHomeModel.naviSupport && !AppHomeModel.isShowLoadingNavi
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    QML_Handler.qmlSendEvtKey(HMIEVENTS.EVT_HOME_SOUND_BEEP_PLAY)
                    AppHomeEngine.requestMAPByTouchWidget()
                }
            }
        }
    }

    // Left solid obsidian surface meeting the map edge seamlessly
    Rectangle {
        id: leftSolidBG
        x: 0; y: 0
        width: loadMap.visible ? (parent.width - content.width + 2) : parent.width
        height: parent.height
        color: "#0A0E16"
    }

    // Seamless Multi-Stop Horizontal Map Fade Gradient (melts obsidian left panel into live map with zero seam)
    LinearGradient {
        id: mapFadeGradient
        visible: loadMap.visible
        x: parent.width - content.width
        y: 0
        width: AppHomeModel.isWideScr ? 396 : 260
        height: parent.height
        start: Qt.point(0, 0)
        end: Qt.point(width, 0)
        gradient: Gradient {
            GradientStop { position: 0.00; color: "#FF0A0E16" }
            GradientStop { position: 0.18; color: "#EB0A0E16" }
            GradientStop { position: 0.42; color: "#B80A0E16" }
            GradientStop { position: 0.68; color: "#600A0E16" }
            GradientStop { position: 0.86; color: "#1F0A0E16" }
            GradientStop { position: 1.00; color: "#000A0E16" }
        }
    }

    // Subtle top statusbar vignette over bright daytime maps so stock top statusbar icons stay crisp
    LinearGradient {
        visible: loadMap.visible
        anchors.right: parent.right
        anchors.top: parent.top
        width: content.width
        height: 98
        start: Qt.point(0, 0)
        end: Qt.point(0, 98)
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#B5080B11" }
            GradientStop { position: 0.6; color: "#44080B11" }
            GradientStop { position: 1.0; color: "#00080B11" }
        }
    }

    // Optional Weather Widget loader (kept 100% compatible with stock telematics)
    Item {
        width: parent.width
        height: 163
        anchors.right: parent.right
        anchors.top: parent.top
        Loader {
            id: load
            anchors.fill: parent
            sourceComponent: isNotSupportWeather ? empty : AppHomeModel.weatherWidgetDL3
            visible: load.status === Loader.Ready
            onLoaded: {
                if (!isNotSupportWeather) {
                    load.item.weatherGuiVariant = AppHomeModel.guiVariant
                }
            }
        }
    }

    // Material 3 Smart Status & Hazard Pills (auto-wrapping Flow: Date, Oil, Ice, Wet/Slip, Fog/Visibility, DPF, Doors, Fuel, TPMS, 12V)
    Flow {
        id: dateTime
        x: 76
        y: height > 52 ? (height > 102 ? 120 : 148) : 182
        width: AppHomeModel.isWideScr ? 932 : 588
        spacing: 10
        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // 1. Date Pill
        Rectangle {
            height: 40
            radius: 20
            width: Math.max(120, dateLabel.implicitWidth + 46)
            color: "#D4172030"
            border.color: "#29FFFFFF"
            border.width: 1

            Rectangle {
                id: dateDot
                width: 8; height: 8; radius: 4
                color: "#64B5F6"
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
            }

            QText {
                id: dateLabel
                anchors.left: dateDot.right; anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 22
                color: "#CBD7EA"
                text: AppHomeModel.dateInfo
            }
        }

        // 2. Live Engine Oil Temperature Pill
        Rectangle {
            visible: itemPage0.oilOk
            height: 40
            radius: 20
            width: visible ? Math.max(96, oilLabel.implicitWidth + 42) : 0
            property bool isWarm: itemPage0.oilTempC >= 90.0
            property bool isCold: itemPage0.oilTempC < 60.0
            property bool isHot: itemPage0.oilTempC >= 118.0
            color: isHot ? "#2EF06A5B" : (isWarm ? "#265BD17A" : (isCold ? "#2464B5F6" : "#D0172030"))
            border.color: isHot ? "#66F06A5B" : (isWarm ? "#555BD17A" : (isCold ? "#4D64B5F6" : "#29FFFFFF"))
            border.width: 1

            Rectangle {
                id: oilDot
                width: 8; height: 8; radius: 4
                color: parent.isHot ? "#F06A5B" : (parent.isWarm ? "#5BD17A" : (parent.isCold ? "#64B5F6" : "#CBD7EA"))
                anchors.left: parent.left; anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
            }

            QText {
                id: oilLabel
                anchors.left: oilDot.right; anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: parent.isHot ? "#FF9488" : (parent.isWarm ? "#7CE89A" : (parent.isCold ? "#90CAF9" : "#D6E0F0"))
                text: "Öl " + Math.round(itemPage0.oilTempC) + " °C"
            }
        }

        // 3. Ice / Snow Hazard Pill ("Glättegefahr") — CAN outside temp <= 4 °C OR Bluelink Live Snow/Sleet/Ice
        Rectangle {
            id: icePill
            visible: (itemPage0.ambOk && itemPage0.ambTempC <= 4.0) || itemPage0.wxSnow
            height: 40
            radius: 20
            width: visible ? Math.max(164, iceLabel.implicitWidth + 48) : 0
            property bool isSubZero: (itemPage0.ambOk && itemPage0.ambTempC <= 0.0) || itemPage0.wxSnow
            color: isSubZero ? "#3838BDF8" : "#2638BDF8"
            border.color: isSubZero ? "#AA7DD3FC" : "#6638BDF8"
            border.width: 1

            Canvas {
                id: iceIcon
                width: 18; height: 18
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                onPaint: {
                    var c = getContext("2d")
                    if (!c) return
                    c.reset()
                    c.strokeStyle = "#7DD3FC"
                    c.lineWidth = 1.8
                    c.lineCap = "round"
                    var cx = 9, cy = 9, r = 7.2
                    for (var i = 0; i < 3; i++) {
                        var a = i * Math.PI / 3.0
                        var dx = Math.cos(a) * r, dy = Math.sin(a) * r
                        c.beginPath(); c.moveTo(cx - dx, cy - dy); c.lineTo(cx + dx, cy + dy); c.stroke()
                        for (var s = -1; s <= 1; s += 2) {
                            var bx = cx + s * dx * 0.62, by = cy + s * dy * 0.62
                            var a1 = a + 0.65, a2 = a - 0.65
                            c.beginPath(); c.moveTo(bx, by); c.lineTo(bx + s * Math.cos(a1) * 2.6, by + s * Math.sin(a1) * 2.6); c.stroke()
                            c.beginPath(); c.moveTo(bx, by); c.lineTo(bx + s * Math.cos(a2) * 2.6, by + s * Math.sin(a2) * 2.6); c.stroke()
                        }
                    }
                }
            }

            QText {
                id: iceLabel
                anchors.left: iceIcon.right; anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: parent.isSubZero ? "#E0F2FE" : "#BAE6FD"
                text: itemPage0.wxSnow && (!itemPage0.ambOk || itemPage0.ambTempC > 4.0)
                      ? "Glätte · Schnee"
                      : ("Glättegefahr · " + Math.round(itemPage0.ambTempC) + " °C")
            }
        }

        // 4. Wet-Road / Slip Hazard Pill ("Rutschgefahr") — Rain Sensor / Wipers (CGW1 0x541) + Bluelink Rain + ESP/TCS (TCS11 0x153)
        Rectangle {
            id: wetPill
            visible: itemPage0.canSlipLvl > 0 || itemPage0.canRainLvl > 0 || itemPage0.wxWet > 0
            height: 40
            radius: 20
            width: visible ? Math.max(168, wetLabel.implicitWidth + 48) : 0
            property bool isEspWarn: itemPage0.canSlipLvl > 0
            property bool isHeavy: itemPage0.canRainLvl >= 3 || itemPage0.wxWet >= 2
            color: isEspWarn ? "#38F59E0B" : (isHeavy ? "#3622D3EE" : "#2622D3EE")
            border.color: isEspWarn ? "#B0FBBF24" : (isHeavy ? "#9967E8F9" : "#6622D3EE")
            border.width: 1
            onIsEspWarnChanged: wetIcon.requestPaint()

            Canvas {
                id: wetIcon
                width: 18; height: 18
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                onPaint: {
                    var c = getContext("2d")
                    if (!c) return
                    c.reset()
                    var col = wetPill.isEspWarn ? "#FCD34D" : "#67E8F9"
                    c.fillStyle = col
                    c.strokeStyle = col
                    c.lineWidth = 1.8
                    c.lineCap = "round"
                    // Sleek raindrop + road wave underneath
                    c.beginPath()
                    c.moveTo(9.0, 1.8)
                    c.bezierCurveTo(12.8, 6.2, 13.5, 8.5, 13.5, 10.2)
                    c.arc(9.0, 10.2, 4.5, 0, Math.PI, false)
                    c.bezierCurveTo(4.5, 8.5, 5.2, 6.2, 9.0, 1.8)
                    c.fill()
                    c.beginPath()
                    c.moveTo(2.5, 16.2)
                    c.quadraticCurveTo(5.8, 14.4, 9.0, 16.0)
                    c.quadraticCurveTo(12.2, 17.6, 15.5, 15.8)
                    c.stroke()
                }
            }

            QText {
                id: wetLabel
                anchors.left: wetIcon.right; anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: wetPill.isEspWarn ? "#FEF3C7" : "#CFFAFE"
                text: itemPage0.canSlipLvl === 2 ? "Rutschgefahr · Traktion!"
                    : (itemPage0.canSlipLvl === 1 ? "ESP / Traktion AUS"
                    : (wetPill.isHeavy ? "Rutschgefahr · Starkregen" : "Rutschgefahr · Nässe"))
            }
        }

        // 5. Poor Visibility / Fog Pill ("Schlechte Sicht") — Bluelink Fog/Mist (40) + Fog Lamps (0x541/0x553) + ADAS Camera Blinded
        Rectangle {
            id: fogPill
            visible: itemPage0.canFogMask > 0 || itemPage0.wxFog
            height: 40
            radius: 20
            width: visible ? Math.max(176, fogLabel.implicitWidth + 48) : 0
            property bool isCamOnly: (itemPage0.canFogMask & 2) !== 0 && !itemPage0.wxFog && (itemPage0.canFogMask & 1) === 0
            color: "#33F59E0B"
            border.color: "#99FBBF24"
            border.width: 1

            Canvas {
                id: fogIcon
                width: 18; height: 18
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                onPaint: {
                    var c = getContext("2d")
                    if (!c) return
                    c.reset()
                    c.strokeStyle = "#FCD34D"
                    c.lineWidth = 2.0
                    c.lineCap = "round"
                    // Three layered horizontal mist/fog waves
                    var ys = [4.5, 9.0, 13.5]
                    for (var i = 0; i < 3; i++) {
                        var y = ys[i], off = (i === 1) ? 2.0 : 0.0
                        c.beginPath()
                        c.moveTo(2.0 + off, y)
                        c.quadraticCurveTo(6.0 + off, y - 1.6, 9.5 + off * 0.5, y)
                        c.quadraticCurveTo(13.0, y + 1.6, 16.0 - (2.0 - off) * 0.5, y)
                        c.stroke()
                    }
                }
            }

            QText {
                id: fogLabel
                anchors.left: fogIcon.right; anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: "#FEF3C7"
                text: fogPill.isCamOnly ? "Schlechte Sicht · Kamera" : "Schlechte Sicht · Nebel"
            }
        }

        // 6. Active Diesel DPF Regeneration Pill ("DPF-Regen aktiv") — prevents accidentally shutting off 1.6 CRDi mid-burn
        Rectangle {
            id: dpfPill
            visible: itemPage0.dpfRegenUds || itemPage0.dpfStat > 0
            height: 40
            radius: 20
            width: visible ? Math.max(156, dpfLabel.implicitWidth + 46) : 0
            color: "#36FB923C"
            border.color: "#99FB923C"
            border.width: 1

            Canvas {
                id: dpfIcon
                width: 18; height: 18
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                onPaint: {
                    var c = getContext("2d")
                    if (!c) return
                    c.reset()
                    c.strokeStyle = "#FDBA74"
                    c.fillStyle = "#FDBA74"
                    c.lineWidth = 1.8
                    c.beginPath()
                    c.rect(3.5, 4.5, 11.0, 9.0)
                    c.stroke()
                    c.beginPath(); c.moveTo(1.5, 9.0); c.lineTo(3.5, 9.0); c.stroke()
                    c.beginPath(); c.moveTo(14.5, 9.0); c.lineTo(16.5, 9.0); c.stroke()
                    c.beginPath(); c.arc(7.0, 9.0, 1.3, 0, Math.PI * 2); c.fill()
                    c.beginPath(); c.arc(11.0, 9.0, 1.3, 0, Math.PI * 2); c.fill()
                }
            }

            QText {
                id: dpfLabel
                anchors.left: dpfIcon.right; anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: "#FFEDD5"
                text: itemPage0.dpfStat >= 2 ? "DPF prüfen!" : "DPF-Regen aktiv"
            }
        }

        // 7. Door / Tailgate / Bonnet Open Pill (CGW1 0x541 + GW_HU_PE_00 0x15D)
        Rectangle {
            id: doorPill
            visible: itemPage0.doorMask > 0
            height: 40
            radius: 20
            width: visible ? Math.max(138, doorLabel.implicitWidth + 42) : 0
            color: "#38EF4444"
            border.color: "#99F87171"
            border.width: 1

            Rectangle {
                id: doorDot
                width: 8; height: 8; radius: 4
                color: "#F87171"
                anchors.left: parent.left; anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
            }

            QText {
                id: doorLabel
                anchors.left: doorDot.right; anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: "#FEE2E2"
                text: (itemPage0.doorMask & 32) !== 0 ? "Motorhaube offen"
                    : ((itemPage0.doorMask & 16) !== 0 ? "Heckklappe offen" : "Tür offen")
            }
        }

        // 8. Low Fuel / Reserve Pill (CLU13 0x50C LowfuelWarn or Range <= 80 km)
        Rectangle {
            id: fuelPill
            visible: itemPage0.lowFuelWarn || (itemPage0.gasDteKm > 0 && itemPage0.gasDteKm <= 80)
            height: 40
            radius: 20
            width: visible ? Math.max(142, fuelLabel.implicitWidth + 42) : 0
            color: "#36EF4444"
            border.color: "#99F87171"
            border.width: 1

            Rectangle {
                id: fuelDot
                width: 8; height: 8; radius: 4
                color: "#FB7185"
                anchors.left: parent.left; anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
            }

            QText {
                id: fuelLabel
                anchors.left: fuelDot.right; anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: "#FFE4E6"
                text: itemPage0.gasDteKm > 0 ? ("Reserve · " + itemPage0.gasDteKm + " km") : "Tankreserve"
            }
        }

        // 9. Tire Pressure (TPMS 0x593) or Weak 12V Battery Pill
        Rectangle {
            id: healthPill
            visible: itemPage0.tpmsAlert || itemPage0.low12vAlert
            height: 40
            radius: 20
            width: visible ? Math.max(148, healthLabel.implicitWidth + 42) : 0
            color: itemPage0.tpmsAlert ? "#38F43F5E" : "#33F59E0B"
            border.color: itemPage0.tpmsAlert ? "#99FB7185" : "#99FBBF24"
            border.width: 1

            Rectangle {
                id: healthDot
                width: 8; height: 8; radius: 4
                color: itemPage0.tpmsAlert ? "#FB7185" : "#FBBF24"
                anchors.left: parent.left; anchors.leftMargin: 15
                anchors.verticalCenter: parent.verticalCenter
            }

            QText {
                id: healthLabel
                anchors.left: healthDot.right; anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 21
                font.bold: true
                color: itemPage0.tpmsAlert ? "#FFE4E6" : "#FEF3C7"
                text: itemPage0.tpmsAlert
                      ? (itemPage0.tpmsMinTxt !== "" ? ("Reifendruck · " + itemPage0.tpmsMinTxt) : "Reifendruck prüfen!")
                      : ("12V schwach · " + itemPage0.low12vTxt)
            }
        }
    }

    // Material 3 Hero Digital Clock (auto-adjusts smoothly when pills wrap onto 2 rows)
    Item {
        id: clock
        x: 72
        y: dateTime.y + dateTime.height + 12
        width: clockRow.width
        height: 156
        scale: clockMa.pressed ? 0.97 : 1.0
        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

        Row {
            id: clockRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            QText {
                font.pixelSize: 136
                font.bold: true
                color: "#F5F8FE"
                verticalAlignment: Text.AlignVCenter
                text: getHourTime()
            }
            QText {
                font.pixelSize: 126
                font.bold: true
                color: "#64B5F6"
                opacity: 0.84
                verticalAlignment: Text.AlignVCenter
                text: getTimeSplit()
            }
            QText {
                font.pixelSize: 136
                font.bold: true
                color: "#F5F8FE"
                verticalAlignment: Text.AlignVCenter
                text: getMinuteTime()
            }
            Rectangle {
                id: clockAMPM
                visible: getAMPMText() !== ""
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                height: 36; radius: 18
                width: visible ? (ampmTxt.implicitWidth + 24) : 0
                color: "#2264B5F6"
                border.color: "#4464B5F6"; border.width: 1
                QText {
                    id: ampmTxt
                    anchors.centerIn: parent
                    font.pixelSize: 20
                    font.bold: true
                    color: "#90CAF9"
                    text: getAMPMText()
                }
            }
        }
    }

    MouseArea {
        id: clockMa
        x: 68; y: 180
        width: Math.max(360, clock.width + 24)
        height: 224
        onClicked: {
            QML_Handler.qmlSendEvtKey(HMIEVENTS.EVT_HOME_SOUND_BEEP_PLAY)
            AppHomeEngine.request_clock()
        }
    }

    // Material 3 Elevated Glass Now-Playing Card ("Songbalken" container behind AppHomeModel.avWidgetHome)
    Rectangle {
        visible: true
        x: 52; y: 505
        width: AppHomeModel.isWideScr ? 936 : 592
        height: 170
        radius: 28
        color: "#55000000"
    }

    Rectangle {
        id: songCardBg
        x: 52; y: 500
        width: AppHomeModel.isWideScr ? 936 : 592
        height: 170
        radius: 28
        scale: avTouch.pressed ? 0.988 : 1.0
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#E31C2434" }
            GradientStop { position: 1.0; color: "#D4121823" }
        }
        border.color: avTouch.pressed ? "#64B5F6" : "#2EFFFFFF"
        border.width: avTouch.pressed ? 2 : 1

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "#2E64B5F6"
            opacity: avTouch.pressed ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }

        // Left vertical Material accent pill (16 px clear of plugin text at x=80)
        Rectangle {
            x: 12; y: 26
            width: 4; height: 118; radius: 2
            color: "#64B5F6"
            opacity: 0.92
        }
    }

    Item {
        id: idAvwidget
        width: AppHomeModel.isWideScr ? 987 : 637
        height: 720

        Loader {
            id: loaderAvwidget
            anchors.fill: parent
            sourceComponent: AppHomeModel.avWidgetHome
        }

        MouseArea {
            id: avTouch
            x: 52; y: 500
            width: AppHomeModel.isWideScr ? 936 : 592
            height: 170
            onClicked: {
                AppHomeEngine.handleAVWidgetAdvanceClicked()
            }
        }
    }

    Q_ThemeImage {
        id: loadingImg
        width: 117
        height: 117
        visible: AppHomeModel.isNaviBinExist && AppHomeModel.naviSupport ? (!AppHomeModel.isNaviAvailable || !AppHomeModel.isNaviBootCompleted) : false
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
            rightMargin: 359
        }
        property int index: 0
        NumberAnimation on index {
            running: loadingImg.visible
            loops: Animation.Infinite
            duration: defineModel.img_loading.length * 33
            easing.type: Easing.Linear
            from: 0
            to: defineModel.img_loading.length - 1
        }
        themeSource: defineModel.img_loading[index]
    }

    Loader {
        id: factoryOSDLoader
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        sourceComponent: AppHomeModel.isFactoryMode ? factoryOSDComponent : null
    }

    Component {
        id: empty
        Item {}
    }

    Component {
        id: factoryOSDComponent
        Item {
            id: factoryOSD
            height: 216
            width: 550
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            visible: AppHomeModel.isFactoryMode
            MouseArea { anchors.fill: parent }
            Rectangle {
                anchors.fill: parent
                radius: 24
                color: "#F018202E"
                border.color: "#55FFB74D"
                border.width: 1
            }
            QText {
                id: contentOSD
                width: AppHomeModel.language == AppHome_Enum.E_LANGUAGE_CN_TC ? 500 : 434
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                anchors.top: parent.top
                anchors.topMargin: 22
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: 30
                color: "#F2F6FC"
                lineHeightMode: Text.FixedHeight
                lineHeight: 42
                text: TranslationsModel.STR_PROFILE_FACTORYMODE_CHANGE_USERMODE_GUIDE + AppHomeModel.textUpdate
            }
            QEnlargedHorizontalButton {
                id: addBtn
                anchors.left: parent.left
                anchors.leftMargin: (parent.width - width) / 2
                anchors.top: parent.top
                anchors.topMargin: 120
                width: 447
                btnWidth: 447
                btnHeight: 82
                labelFont: "HKMC_FONT_R"
                icons: [defineModel.home_factorymode_btn_n, defineModel.home_factorymode_btn_p, ""]
                label: TranslationsModel.STR_PROFILE_FACTORYMODE_SWITCH_TO_USERMODE + AppHomeModel.textUpdate
                txtColor: "#000000"
                labelSize: ConstantModel.FONT_SIZE_39
                isBeepSound: true
                mouseEnable: true
                onButtonClicked: AppHomeEngine.onClickSwitchMode()
            }
        }
    }
}
EOF

  # Material 3 Timed Progress Bar inside Songbalken (MediaWidget/common/QHMI_PlayingProgess.qml)
  cat > "$D/homemain/QHMI_PlayingProgess.qml" <<'EOF'
import QtQuick 2.0
import MW.Def 1.0

Item {
    id: root
    width: forHomeWidgetAdvanced ? (MediaWidgetModelFront.is8InchesScreen ? 520 : 868) : 627
    height: 20

    property int position: 0
    property int totalTime: 0
    property int roundCoef: 1000
    property bool isNotSupportVideo: false
    property bool forHomeWidgetAdvanced: false
    property string dayNightSuffixProgress: ""
    property bool isNewGuiPlayingProgress: false
    property int progressbar_value: 0

    onPositionChanged: updatePosition(position)
    onTotalTimeChanged: updatePosition(position)
    onWidthChanged: updatePosition(position)

    function initialize() { updatePosition(position) }
    function updatePosition(pos) { moveCircle(pos) }

    function moveCircle(ms) {
        var distance = 0
        var roundPos = Math.floor(ms / roundCoef) * roundCoef
        var delta = 1000 - (ms - roundPos)
        if ((delta < 50) && (delta > 0)) roundPos = roundPos + 1000
        var roundTotal = Math.floor(totalTime / roundCoef) * roundCoef
        var progWidth = root.width
        if (roundTotal > 0 && progWidth > 0) {
            distance = Math.floor(roundPos * progWidth / roundTotal)
            if (distance > progWidth) distance = progWidth
            if (distance < 0) distance = 0
        }
        progressbar_value = distance
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.top: parent.top
        width: parent.width
        height: 8
        radius: 4
        color: "#273142"

        Rectangle {
            id: fill
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            radius: 4
            width: root.progressbar_value > 0 ? Math.max(8, root.progressbar_value) : 0
            color: "#64B5F6"
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            visible: root.progressbar_value > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14; radius: 7
            x: Math.max(0, Math.min(parent.width - width, fill.width - width / 2))
            color: "#F5F8FF"
            border.color: "#64B5F6"
            border.width: 2
        }
    }

    Component.onCompleted: initialize()
}
EOF

  # Material 3 Streaming Bar inside Songbalken (Android Auto / CarPlay / Sound of Nature)
  cat > "$D/homemain/QHMI_PlayerProgessSoundOfNature.qml" <<'EOF'
import MW.Def 1.0
import QtQuick 2.0
import MediaWidgetQMLConst 1.0

Item {
    id: root
    property bool isWidget: false
    property bool isRunning: true
    property string dayNightSuffixPlayerProgressSoN: ""
    property bool isGenesisProgressSoN: false
    width: isWidget ? (MediaWidgetModelFront.is8InchesScreen ? 520 : 868) : 640
    height: isWidget ? 8 : 10

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: "#252F40"
        clip: true

        Rectangle {
            id: wave
            y: 0
            height: parent.height
            width: Math.round(parent.width * 0.28)
            radius: height / 2
            color: "#64B5F6"
            opacity: 0.88
            x: 0

            SequentialAnimation on x {
                running: root.visible
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: Math.max(0, track.width - wave.width); duration: 2200; easing.type: Easing.InOutSine }
                NumberAnimation { from: Math.max(0, track.width - wave.width); to: 0; duration: 2200; easing.type: Easing.InOutSine }
            }
        }
    }
}
EOF

  # Material 3 Bluetooth Audio Songbalken Progress & Streaming Bars
  cat > "$D/homemain/QHMI_Progress.qml" <<'EOF'
import QtQuick 2.0

Item {
    id: root
    width: BTAudioWidgetFront.is8InchesScreen ? 520 : 868
    height: 12

    property double currentTime: BTAudioWidgetFront.currentTime
    property double totalTime: BTAudioWidgetFront.totalTime
    property double position: (currentTime <= totalTime && totalTime > 0) ? currentTime : 0
    property real ratio: (totalTime > 0) ? Math.max(0.0, Math.min(1.0, position / totalTime)) : 0.0

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        width: parent.width
        height: 8
        radius: 4
        color: "#273142"

        Rectangle {
            id: fill
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            radius: 4
            width: root.ratio > 0 ? Math.max(8, Math.round(parent.width * root.ratio)) : 0
            color: "#64B5F6"
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            visible: root.ratio > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14; radius: 7
            x: Math.max(0, Math.min(parent.width - width, fill.width - width / 2))
            color: "#F5F8FF"
            border.color: "#64B5F6"
            border.width: 2
        }
    }
}
EOF

  cat > "$D/homemain/QHMI_Progress_Animation.qml" <<'EOF'
import QtQuick 2.4

Item {
    id: root
    height: 8
    width: BTAudioWidgetFront.is8InchesScreen ? 520 : 868
    property bool isSupportPlayMusic: (BTAudioWidgetFront.isWidgetVisible || BTAudioWidgetFront.isHideButtonSS) && BTAudioWidgetFront.playStatus

    Rectangle {
        id: track
        anchors.fill: parent
        radius: 4
        color: "#252F40"
        clip: true

        Rectangle {
            id: wave
            y: 0
            height: parent.height
            width: Math.round(parent.width * 0.28)
            radius: 4
            color: "#64B5F6"
            opacity: root.isSupportPlayMusic ? 0.88 : 0.35
            x: 0

            SequentialAnimation on x {
                running: root.visible && root.isSupportPlayMusic
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: Math.max(0, track.width - wave.width); duration: 2200; easing.type: Easing.InOutSine }
                NumberAnimation { from: Math.max(0, track.width - wave.width); to: 0; duration: 2200; easing.type: Easing.InOutSine }
            }
        }
    }
}
EOF

  # Material 3 DAB / FM Radio HomeScreen Songbalken
  cat > "$D/homemain/QHMI_RadioWidget_ScreenMain_EURADIO_HomeScreen.qml" <<'EOF'
import QtQuick 2.0
import "../Js/Defines.js" as Defs
import RADIO_ENUMS 1.0
import ImageItem 1.0

Item {
    id: idRadioHomeWidget
    StringInfo { id: stringInfo }

    Item {
        id: idRadioWidgetBandNameContainer
        anchors.top: parent.top
        anchors.topMargin: 548
        anchors.left: parent.left
        anchors.leftMargin: 80
        Text {
            id: idRadioWidgetBandName
            width: 868
            anchors.verticalCenter: parent.top
            anchors.left: parent.left
            elide: Text.ElideRight
            color: "#F4F7FC"
            font.pixelSize: 35
            font.bold: true
            text: (RadioWidgetModel.isAVOffStatus || RadioWidgetModel.isRadioOff)
                  ? (RadioWidgetModel.isAVOffStatus
                     ? (getSourceRadio() + " " + RadioStringInfo.SS_STR_EURADIO_AVOFF + RadioWidgetModel.textUpdate)
                     : (RadioStringInfo.SS_STR_EURADIO_RADIOOFF + RadioWidgetModel.textUpdate))
                  : ((RadioWidgetModel.frequency == "")
                     ? (RadioWidgetModel.noChannelName == "" ? RadioWidgetModel.stationName : RadioWidgetModel.noChannelName)
                     : (RadioWidgetModel.frequency + " " + RadioWidgetModel.stationName))
        }
    }

    Item {
        id: idRadioWidgetStationNameContainer
        visible: (!RadioWidgetModel.isRadioOff && !RadioWidgetModel.isAVOffStatus)
        anchors.top: parent.top
        anchors.topMargin: 598
        anchors.left: parent.left
        anchors.leftMargin: 80
        Text {
            id: idRadioWidgetStationName
            width: 868
            anchors.verticalCenter: parent.top
            anchors.left: parent.left
            elide: Text.ElideRight
            color: RadioWidgetModel.presearch ? "#64B5F6" : "#96A5BC"
            font.pixelSize: 30
            text: (RadioWidgetModel.radioText !== undefined && RadioWidgetModel.radioText !== "")
                  ? RadioWidgetModel.radioText
                  : getSourceRadio()
        }
    }

    Rectangle {
        id: idRadioWidgetStreaming
        visible: (!RadioWidgetModel.isRadioOff && !RadioWidgetModel.isAVOffStatus)
        anchors.top: parent.top
        anchors.topMargin: 639
        anchors.left: parent.left
        anchors.leftMargin: 80
        width: 868
        height: 8
        radius: 4
        color: "#252F40"
        clip: true

        Rectangle {
            id: rWave
            height: parent.height
            width: 240
            radius: 4
            color: "#64B5F6"
            opacity: 0.88
            x: 0

            SequentialAnimation on x {
                running: idRadioWidgetStreaming.visible
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: 628; duration: 2200; easing.type: Easing.InOutSine }
                NumberAnimation { from: 628; to: 0; duration: 2200; easing.type: Easing.InOutSine }
            }
        }
    }

    function getSourceRadio() {
        switch (RadioWidgetModel.sourceRadio) {
        case RADIO_ENUMS.E_RADIO_SOURCE_AM:
        case RADIO_ENUMS.E_RADIO_SOURCE_EU_AM:
            return "AM"
        case RADIO_ENUMS.E_RADIO_SOURCE_EU_DABFM:
            return RadioWidgetModel.bDabOnOff ? "DAB / FM" : "FM"
        default:
            return "FM"
        }
    }

    Connections {
        target: RadioFunction
        onRetranslateUi: stringInfo.retranslateUi(languageId)
    }
}
EOF
}

do_homemain() {
  if [ "$1" = "on" ]; then
    [ -d "$HS_HOME" ] || return 0
    write_homemain
    bind_one "$D/homemain/Screen_HomeScreen_Widget_Advanced.qml" "$HS_HOME/Screen_HomeScreen_Widget_Advanced.qml"
    [ -d "$MW_ADV" ] && bind_one "$D/homemain/QHMI_PlayingProgess.qml" "$MW_ADV/QHMI_PlayingProgess.qml"
    [ -d "$MW_ADV" ] && bind_one "$D/homemain/QHMI_PlayerProgessSoundOfNature.qml" "$MW_ADV/QHMI_PlayerProgessSoundOfNature.qml"
    [ -d "$BT_ADV" ] && bind_one "$D/homemain/QHMI_Progress.qml" "$BT_ADV/QHMI_Progress.qml"
    [ -d "$BT_ADV" ] && bind_one "$D/homemain/QHMI_Progress_Animation.qml" "$BT_ADV/QHMI_Progress_Animation.qml"
    [ -d "$RAD_ADV" ] && bind_one "$D/homemain/QHMI_RadioWidget_ScreenMain_EURADIO_HomeScreen.qml" "$RAD_ADV/QHMI_RadioWidget_ScreenMain_EURADIO_HomeScreen.qml"
    echo "material-extras: HOMEMAIN ON" >>"$L"
  else
    unbind_one "$HS_HOME/Screen_HomeScreen_Widget_Advanced.qml"
    unbind_one "$MW_ADV/QHMI_PlayingProgess.qml"
    unbind_one "$MW_ADV/QHMI_PlayerProgessSoundOfNature.qml"
    unbind_one "$BT_ADV/QHMI_Progress.qml"
    unbind_one "$BT_ADV/QHMI_Progress_Animation.qml"
    unbind_one "$RAD_ADV/QHMI_RadioWidget_ScreenMain_EURADIO_HomeScreen.qml"
    echo "material-extras: HOMEMAIN OFF" >>"$L"
  fi
}

# ============================================================ 6. SMOOTH 60 FPS MOTION & TOUCH ENGINE (SMOOTH_UI)
# Replaces Hyundai's 4-frame 960 px Easing.InCubic jumps, 35000/50000 brick-wall swipe stops, 100 ms touch pressDelay,
# and SnapToItem list teleports with modern Material 3 OutCubic micro-glides (56 px / 205 ms - never 0 ms!) and smooth
# kinetic scrolling across AppHomeScreen, AppSetup, AppMediaPlayer, and BluetoothHMI.
HS_ROOT=/app/share/AppHomeScreen/qml_new2.0
AS_ROOT="/app/share/App""Setup/qml_""new2.0"

write_smooth() {
  mkdir -p "$D/smooth"

  cat > "$D/smooth/QMainScreenAnimation.qml" <<'EOF'
import QtQuick 2.2
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Q_Item {
    id: root
    property Item opacityTarget: root.parent
    property Item positionTarget: null
    property int aniDuration: 205
    signal scrTransitionComplete(bool _isComplete)

    function startAnimation() {
        if (AppHomeModel.preventScreenAnimation) {
            return
        }
        if (!AppHomeModel.isStopAni) {
            AppHomeModel.editHomeWidgetPos = 0
            opacityTarget.opacity = 0.0
            positionTarget.x = 56
            opacityAnimator.start()
            xAnimator.start()
            positionTarget.enabled = false
        } else {
            xAnimator.stop()
            opacityAnimator.stop()
            opacityTarget.opacity = 1.0
            positionTarget.x = 0
            positionTarget.enabled = true
        }
    }

    OpacityAnimator {
        id: opacityAnimator
        target: opacityTarget
        from: 0.0
        to: 1.0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
    }

    XAnimator {
        id: xAnimator
        target: positionTarget
        from: 56
        to: 0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
        onRunningChanged: {
            if (!running) {
                scrTransitionComplete(true)
                positionTarget.enabled = true
            }
        }
    }

    Connections {
        target: AppHomeModel
        onSwitchToOtherApp: {
            xAnimator.stop()
            opacityAnimator.stop()
            opacityTarget.opacity = 1.0
            positionTarget.x = 0
        }
    }

    Component.onDestruction: {
        AppHomeModel.isStopAni = false
    }
}
EOF

  cat > "$D/smooth/QPopupAnimationItem.qml" <<'EOF'
import QtQuick 2.2
import HMIEVENTS 1.0

Item {
    id: root
    function startCloseAnimation() { fadeOut.running = true }
    function startOpenAnimation() { fadeIn.running = true }
    signal closePopupFinish()

    opacity: 0
    property int aniDuration: 165

    OpacityAnimator {
        id: fadeIn
        target: root
        from: 0.0
        to: 1.0
        easing.type: Easing.OutCubic
        duration: root.aniDuration
        running: false
    }

    OpacityAnimator {
        id: fadeOut
        target: root
        from: 1.0
        to: 0.0
        easing.type: Easing.InCubic
        duration: 135
        running: false
        onStopped: closePopupFinish()
    }

    Connections {
        target: AppHomeModel
        onSwitchToOtherApp: {
            if (fadeOut.running) {
                fadeOut.stop()
                if (fadeOut.target) fadeOut.target.opacity = 0
            }
            if (fadeIn.running) {
                fadeIn.stop()
                if (fadeIn.target) fadeIn.target.opacity = 1
            }
        }
    }
}
EOF

  cat > "$D/smooth/QMainScrFadeInAnimation.qml" <<'EOF'
import QtQuick 2.2
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Q_Item {
    id: root
    property Item opacityTarget: root.parent
    property Item positionTarget: null
    property int aniDuration: 220
    signal scrTransitionComplete(bool _isComplete)

    function startAnimation() {
        if (AppHomeModel.preventScreenAnimation) return
        if (!AppHomeModel.isStopAni) {
            AppHomeModel.editHomeWidgetPos = 0
            opacityTarget.opacity = 0.0
            positionTarget.x = 0
            positionTarget.scale = 1.018
            opacityAnimator.start()
            scaleAnimator.start()
            positionTarget.enabled = false
        } else {
            scaleAnimator.stop()
            opacityAnimator.stop()
            opacityTarget.opacity = 1.0
            positionTarget.x = 0
            positionTarget.scale = 1.0
            positionTarget.enabled = true
        }
    }

    OpacityAnimator {
        id: opacityAnimator
        target: opacityTarget
        from: 0.0
        to: 1.0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
    }

    ScaleAnimator {
        id: scaleAnimator
        target: positionTarget
        from: 1.018
        to: 1.0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
        onRunningChanged: {
            if (!running) {
                scrTransitionComplete(true)
                positionTarget.enabled = true
            }
        }
    }

    Connections {
        target: AppHomeModel
        onSwitchToOtherApp: {
            scaleAnimator.stop()
            opacityAnimator.stop()
            opacityTarget.opacity = 1.0
            positionTarget.scale = 1.0
        }
    }

    Component.onDestruction: {
        AppHomeModel.isStopAni = false
    }
}
EOF

  cat > "$D/smooth/QListViewHomePage.qml" <<'EOF'
import QtQuick 2.3

ListView {
    id: rootLsv
    property real posDownX: 0
    property real posUpX: 0
    highlightMoveDuration: 220
    highlightMoveVelocity: -1

    onMovingChanged: {
        if (rootLsv.moving) {
            posDownX = contentX
        }
    }

    onFlickStarted: {
        posUpX = contentX
        var distance = Math.abs(posUpX - posDownX)
        if (distance < 34) {
            cancelFlick()
            returnToBounds()
        }
    }
}
EOF

  cat > "$D/smooth/QSubListMenu.qml" <<'EOF'
import QtQuick 2.0
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Item {
    id: root
    property int    selectIndex:    -1
    property int    focusIndex:     0
    property alias  listInteractive: lstview.interactive
    property alias  model:           lstview.model
    property alias  count:           lstview.count
    property alias  contentY:        lstview.contentY
    property alias  contentHeight:   lstview.contentHeight
    property alias  contentX:        lstview.contentX
    property alias  currentIndex:    lstview.currentIndex
    property alias  currentItem:     lstview.currentItem
    property alias  delegate:        lstview.delegate
    property alias  interactive:     lstview.interactive
    property alias  lstviewHight:    lstview.height
    property real _Curv_AFactor: -0.00125
    property real _Curv_BFactor: 435
    property real _Curv_CFactor: 0
    property real _Curv_YOffset: 20
    signal itemClicked(var index)
    signal movementEnded()

    function calc_X(index) {
        var currentY = calc_Y(index)
        return ((_Curv_AFactor * currentY * (currentY - _Curv_BFactor))) + _Curv_CFactor
    }

    function calc_Y(index) {
        return index * 112 - lstview.contentY - _Curv_YOffset
    }

    function calc_Visible(index) {
        var currentY = calc_Y(index)
        return !(currentY < -67 || currentY >= (ConstantModel.DELEGATE_SUBLIST_Y * 4.6))
    }

    function positionViewAtIndex(index, mode) {
        lstview.positionViewAtIndex(index, mode)
    }

    ListView {
        id: lstview
        anchors.left: parent.left; anchors.leftMargin: 397
        y: ConstantModel.LSTVIEW_SUB_Y
        width: ConstantModel.LSTVIEW_SUB_WIDTH
        height: 550
        interactive: true
        boundsBehavior: Flickable.DragAndOvershootBounds
        snapMode: ListView.NoSnap
        flickDeceleration: 2200
        maximumFlickVelocity: 4600
        clip: true
        onMovementEnded: {
            root.movementEnded()
        }
    }
}
EOF

  cat > "$D/smooth/QHMI_ScreenAnimationItem.qml" <<'EOF'
import QtQuick 2.2

Item {
    id: root
    property Item target: null
    property int aniDuration: 205
    property bool isMusic: false

    function startAnimation() {
        if (!isMusic) {
            target.opacity = 0.01
            opacityAnimator.restart()
        }
        target.x = 56
        xAnimator.restart()
    }

    OpacityAnimator {
        id: opacityAnimator
        target: root.target
        from: 0.0
        to: 1.0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
        alwaysRunToEnd: true
    }

    XAnimator {
        id: xAnimator
        target: root.target
        from: 56
        to: 0
        duration: root.aniDuration
        easing.type: Easing.OutCubic
        alwaysRunToEnd: true
    }
}
EOF

  cat > "$D/smooth/QHMI_PopupAnimationItem.qml" <<'EOF'
import QtQuick 2.2

Item {
    id: root
    property int durationAnimation: 165
    function startCloseAnimation() { fadeOut.running = true }
    function startOpenAnimation() { fadeIn.running = true }
    signal closePopupFinish
    opacity: 0

    OpacityAnimator {
        id: fadeIn
        target: root
        from: 0.0
        to: 1.0
        duration: root.durationAnimation
        easing.type: Easing.OutCubic
        running: false
    }

    OpacityAnimator {
        id: fadeOut
        target: root
        from: 1.0
        to: 0.0
        duration: 135
        easing.type: Easing.InCubic
        running: false
        onStopped: closePopupFinish()
    }
}
EOF

  # Patch stock swipe & list physics cleanly in RAM (only when NOT already mounted, so we always read pristine stock!)
  if [ -f "$HS_ROOT/HomeScreen/QHMI_HomeScreenMain_Advanced.qml" ] && ! is_mnt "$HS_ROOT/HomeScreen/QHMI_HomeScreenMain_Advanced.qml"; then
    sed -e 's/flickDeceleration:[[:space:]]*35000/flickDeceleration: 4200; highlightMoveDuration: 220; highlightMoveVelocity: -1; maximumFlickVelocity: 5400/' \
        -e 's/pressDelay:[[:space:]]*currentIndex[[:space:]]*==[[:space:]]*0[[:space:]]*?[[:space:]]*0[[:space:]]*:[[:space:]]*100/pressDelay: currentIndex == 0 ? 0 : 32/' \
        "$HS_ROOT/HomeScreen/QHMI_HomeScreenMain_Advanced.qml" > "$D/smooth/QHMI_HomeScreenMain_Advanced.qml"
  fi
  if [ -f "$HS_ROOT/component/QCustomizedMenuListAllowEmpty.qml" ] && ! is_mnt "$HS_ROOT/component/QCustomizedMenuListAllowEmpty.qml"; then
    sed -e 's/flickDeceleration:[[:space:]]*50000/flickDeceleration: 4200; highlightMoveDuration: 220; highlightMoveVelocity: -1; maximumFlickVelocity: 5400/' \
        -e 's/pressDelay:[[:space:]]*totalPagesDisplay[[:space:]]*>[[:space:]]*1[[:space:]]*?[[:space:]]*100[[:space:]]*:[[:space:]]*0/pressDelay: totalPagesDisplay > 1 ? 32 : 0/' \
        "$HS_ROOT/component/QCustomizedMenuListAllowEmpty.qml" > "$D/smooth/QCustomizedMenuListAllowEmpty.qml"
  fi
  if [ -f "$HS_ROOT/component/QCustomizedMenuList.qml" ] && ! is_mnt "$HS_ROOT/component/QCustomizedMenuList.qml"; then
    sed -e 's/flickDeceleration:[[:space:]]*2000/flickDeceleration: 4200; highlightMoveDuration: 220; highlightMoveVelocity: -1; maximumFlickVelocity: 5400/' \
        "$HS_ROOT/component/QCustomizedMenuList.qml" > "$D/smooth/QCustomizedMenuList.qml"
  fi
  if [ -f "$HS_ROOT/component/common/QListVew.qml" ] && ! is_mnt "$HS_ROOT/component/common/QListVew.qml"; then
    sed -e 's/boundsBehavior:/flickDeceleration: 2200; maximumFlickVelocity: 4600; boundsBehavior:/' \
        -e 's/if(rootlsv\.count > numberItemInview){/if(false \&\& rootlsv.count > numberItemInview){/' \
        "$HS_ROOT/component/common/QListVew.qml" > "$D/smooth/QListVew.qml"
  fi
  if [ -f "$MP_BASE/components/qhmi_listview/QHMI_ListViewCommon.qml" ] && ! is_mnt "$MP_BASE/components/qhmi_listview/QHMI_ListViewCommon.qml"; then
    sed -e 's/orientation:[[:space:]]*ListView\.Vertical/orientation: ListView.Vertical; flickDeceleration: 2200; maximumFlickVelocity: 4600; boundsBehavior: Flickable.DragAndOvershootBounds/' \
        "$MP_BASE/components/qhmi_listview/QHMI_ListViewCommon.qml" > "$D/smooth/QHMI_ListViewCommon.qml"
  fi
  if [ -f "$BT_BASE/General_Listview.qml" ] && ! is_mnt "$BT_BASE/General_Listview.qml"; then
    sed -e 's/boundsBehavior[[:space:]]*:[[:space:]]*Flickable\.StopAtBounds/boundsBehavior: Flickable.DragAndOvershootBounds; flickDeceleration: 2200; maximumFlickVelocity: 4600/' \
        -e 's/snapMode:[[:space:]]*ListView\.SnapToItem/snapMode: ListView.NoSnap/' \
        "$BT_BASE/General_Listview.qml" > "$D/smooth/General_Listview.qml"
  fi
  if [ -f "$AS_ROOT/main.qml" ] && ! is_mnt "$AS_ROOT/main.qml"; then
    sed -e 's/property int aniDuration:[[:space:]]*150/property int aniDuration: 205/' \
        -e 's/property int startX:[[:space:]]*root\.width\/2/property int startX: 56/' \
        -e 's/easing\.type:[[:space:]]*Easing\.InCubic/easing.type: Easing.OutCubic/g' \
        -e 's/easing\.type:[[:space:]]*Easing\.OutQuad/easing.type: Easing.OutCubic/g' \
        "$AS_ROOT/main.qml" > "$D/smooth/as_main.qml"
  fi
  if [ -f "$AS_ROOT/components/QHMI_ListView.qml" ] && ! is_mnt "$AS_ROOT/components/QHMI_ListView.qml"; then
    sed -e 's/snapMode:[[:space:]]*ListView\.SnapToItem/snapMode: ListView.NoSnap; flickDeceleration: 2200; maximumFlickVelocity: 4600; boundsBehavior: Flickable.DragAndOvershootBounds/' \
        "$AS_ROOT/components/QHMI_ListView.qml" > "$D/smooth/as_QHMI_ListView.qml"
  fi
  if [ -f "$AS_ROOT/components/common/Q_ListView.qml" ] && ! is_mnt "$AS_ROOT/components/common/Q_ListView.qml"; then
    sed -e 's/snapMode:[[:space:]]*ListView\.SnapToItem/snapMode: ListView.NoSnap; flickDeceleration: 2200; maximumFlickVelocity: 4600; boundsBehavior: Flickable.DragAndOvershootBounds/' \
        "$AS_ROOT/components/common/Q_ListView.qml" > "$D/smooth/as_Q_ListView.qml"
  fi
}

do_smooth() {
  if [ "$1" = "on" ]; then
    write_smooth
    bind_one "$D/smooth/QMainScreenAnimation.qml" "$HS_ROOT/component/QMainScreenAnimation.qml"
    bind_one "$D/smooth/QPopupAnimationItem.qml" "$HS_ROOT/component/common/QPopupAnimationItem.qml"
    bind_one "$D/smooth/QMainScrFadeInAnimation.qml" "$HS_ROOT/NMode/Component/QMainScrFadeInAnimation.qml"
    bind_one "$D/smooth/QListViewHomePage.qml" "$HS_ROOT/component/QListViewHomePage.qml"
    bind_one "$D/smooth/QSubListMenu.qml" "$HS_ROOT/component/QSubListMenu.qml"
    bind_one "$D/smooth/QHMI_HomeScreenMain_Advanced.qml" "$HS_ROOT/HomeScreen/QHMI_HomeScreenMain_Advanced.qml"
    bind_one "$D/smooth/QCustomizedMenuListAllowEmpty.qml" "$HS_ROOT/component/QCustomizedMenuListAllowEmpty.qml"
    bind_one "$D/smooth/QCustomizedMenuList.qml" "$HS_ROOT/component/QCustomizedMenuList.qml"
    bind_one "$D/smooth/QListVew.qml" "$HS_ROOT/component/common/QListVew.qml"
    bind_one "$D/smooth/QHMI_ScreenAnimationItem.qml" "$MP_BASE/components/common/QHMI_ScreenAnimationItem.qml"
    bind_one "$D/smooth/QHMI_PopupAnimationItem.qml" "$MP_BASE/components/common/QHMI_PopupAnimationItem.qml"
    bind_one "$D/smooth/QHMI_ListViewCommon.qml" "$MP_BASE/components/qhmi_listview/QHMI_ListViewCommon.qml"
    bind_one "$D/smooth/General_Listview.qml" "$BT_BASE/General_Listview.qml"
    bind_one "$D/smooth/as_main.qml" "$AS_ROOT/main.qml"
    bind_one "$D/smooth/as_QHMI_ListView.qml" "$AS_ROOT/components/QHMI_ListView.qml"
    bind_one "$D/smooth/as_Q_ListView.qml" "$AS_ROOT/components/common/Q_ListView.qml"
    echo "material-extras: SMOOTH ON (Material 3 OutCubic 56px glides & 60 FPS kinetic swipe/scroll physics)" >>"$L"
  else
    unbind_one "$HS_ROOT/component/QMainScreenAnimation.qml"
    unbind_one "$HS_ROOT/component/common/QPopupAnimationItem.qml"
    unbind_one "$HS_ROOT/NMode/Component/QMainScrFadeInAnimation.qml"
    unbind_one "$HS_ROOT/component/QListViewHomePage.qml"
    unbind_one "$HS_ROOT/component/QSubListMenu.qml"
    unbind_one "$HS_ROOT/HomeScreen/QHMI_HomeScreenMain_Advanced.qml"
    unbind_one "$HS_ROOT/component/QCustomizedMenuListAllowEmpty.qml"
    unbind_one "$HS_ROOT/component/QCustomizedMenuList.qml"
    unbind_one "$HS_ROOT/component/common/QListVew.qml"
    unbind_one "$MP_BASE/components/common/QHMI_ScreenAnimationItem.qml"
    unbind_one "$MP_BASE/components/common/QHMI_PopupAnimationItem.qml"
    unbind_one "$MP_BASE/components/qhmi_listview/QHMI_ListViewCommon.qml"
    unbind_one "$BT_BASE/General_Listview.qml"
    unbind_one "$AS_ROOT/main.qml"
    unbind_one "$AS_ROOT/components/QHMI_ListView.qml"
    unbind_one "$AS_ROOT/components/common/Q_ListView.qml"
    echo "material-extras: SMOOTH OFF" >>"$L"
  fi
}

get_cfg() {
  _v=$(sed -n "s/^$1=\([01]\)$/\1/p" /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
  echo "${_v:-1}"
}

case "${1:-apply}" in
  call)     do_call     "${2:-on}" ;;
  widgets)  do_widgets  "${2:-on}" ;;
  media)    do_media    "${2:-on}" ;;
  home)     do_home     "${2:-on}" ;;
  homemain) do_homemain "${2:-on}" ;;
  smooth)   do_smooth   "${2:-on}" ;;
  apply|*)
    [ "$(get_cfg MATERIAL_CALL)" = "1" ]     && do_call on     || do_call off
    [ "$(get_cfg MATERIAL_WIDGETS)" = "1" ]  && do_widgets on  || do_widgets off
    [ "$(get_cfg MATERIAL_MEDIA)" = "1" ]    && do_media on    || do_media off
    [ "$(get_cfg MATERIAL_HOME)" = "1" ]     && do_home on     || do_home off
    [ "$(get_cfg MATERIAL_HOMEMAIN)" = "1" ] && do_homemain on || do_homemain off
    [ "$(get_cfg SMOOTH_UI)" = "1" ]         && do_smooth on   || do_smooth off
    ;;
esac
