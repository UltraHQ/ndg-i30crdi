#!/bin/sh
# RAM-only Material 3 System UI Overhaul for Gen5W (qml_new2.0 / AppStandbyClock new_qml):
# 1. Boot & User-Switch Welcome Screen (Screen_AppStandbyClock_Confirm_Profile.qml & Confirm.qml):
#    Replaces the wall of legal warning text with a personalized time-of-day Material 3 greeting
#    ("Guten Morgen, Emre" / "Guten Tag, Emre" / "Guten Abend, Emre" / "Gute Nacht, Emre"),
#    Material 3 profile cards, and pill buttons (100% compatible with startup-confirm auto-press).
# 2. Standby Digital Clock (Screen_AppStandbyClock_Digital.qml):
#    Minimalist Material You / Pixel lockscreen clock + subtle live engine/battery status pill.
# 3. System Popups & Call Banners (SystemPopup/qml_new2.0/Component/common):
#    Upgrades all 45+ NotificationManager popups via QVerticalButton, QHorizontalButton & PopupItem
#    into rounded Material 3 dark cards (radius 28) & pill buttons.
# 4. Top Statusbar (Statusbar/qml_new2.0) & Right Side Panel (AssistantWindow/qml):
#    Material 3 dark top app bar (#F010141B), tonal pill buttons, and dark Material side panel.
L="${L:-/dev/null}"
D=/tmp/.ndg_material_ui
MSTATE=/tmp/.ndg_mounts

SBC_BASE=/app/share/AppStandbyClock/new_qml
STT_BASE=/app/share/Statusbar/qml_new2.0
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
  is_mnt "$_tgt" || return 1
  _u=0
  while [ $_u -lt 3 ] && is_mnt "$_tgt"; do
    umount "$_tgt" 2>>"$L" || umount -l "$_tgt" 2>>"$L" || break
    _u=$((_u + 1))
  done
  return 0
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

write_early_qml() {
  mkdir -p "$D/sbc" "$D/stt"

  # 1. Material 3 Pill Button for AppStandbyClock (QHMI_ToggleButton.qml)
  cat > "$D/sbc/QHMI_ToggleButton.qml" <<'EOF'
import QtQuick          2.0
import HMIEVENTS        1.0
import "../components"
import "../components/common"

QItem {
    id: root
    state: mousePressed | mousePresseLong ? "press" : "norm"

    property var    iconsLeft:     [ImagesModel.co_btn_bottom_l_n, ImagesModel.co_btn_bottom_l_p, ImagesModel.co_btn_bottom_l_f]
    property var    iconsMid:      [ImagesModel.co_btn_bottom_m_n, ImagesModel.co_btn_bottom_m_p, ImagesModel.co_btn_bottom_m_f]
    property var    iconsRight:    [ImagesModel.co_btn_bottom_r_n, ImagesModel.co_btn_bottom_r_p, ImagesModel.co_btn_bottom_r_f]
    property alias  label:      label.text
    property alias  labelSize:  label.font.pixelSize
    property alias  labelColor: label.color
    property alias  labelBold:  label.font.bold
    property bool   mouseClicked: false
    property bool   isPrimary: false

    property real widthLeftMultiple: 1.0
    property real widthRightMultiple: 1.0
    property real heightTopMultiple: 1.0
    property real heightBottomMultiple: 1.0

    signal btnClicked()
    signal btnPressed()
    signal btnCancel()

    Rectangle {
        id: pillBg
        anchors.fill: parent
        anchors.margins: 2
        radius: Math.min(38, Math.floor(height / 2))
        color: !root.enabled ? "#171C26"
               : (root.state === "press"
                  ? (root.isPrimary ? "#3973C4" : "#2D384B")
                  : (root.isPrimary ? "#285799" : "#1E2533"))
        border.color: !root.enabled ? "#1CFFFFFF"
                      : (root.state === "press" ? "#90CAF9"
                         : (root.isPrimary ? "#64B5F6" : "#33FFFFFF"))
        border.width: (root.isPrimary || root.state === "press") ? 2 : 1
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    QText {
        id: label
        anchors.centerIn: parent
        color: !root.enabled ? "#647084" : (root.isPrimary ? "#FFFFFF" : "#E4ECF7")
    }

    MouseArea {
        id: mouse
        width: (widthLeftMultiple + widthRightMultiple) * (parent.width / 2)
        height: (heightTopMultiple + heightBottomMultiple) * (parent.height / 2)
        anchors {
            left: parent.left
            leftMargin: (1 - widthLeftMultiple) * parent.width / 2
            top: parent.top
            topMargin: (1 - heightTopMultiple) * parent.height / 2
        }
        enabled: root.enabled
        onPressed: { itemPressed() }
        onCanceled: { mousePressed = false; mousePresseLong = false }
        onReleased: {
            if (mousePressed || mousePresseLong) {
                if (usingBeepSound == true) {
                    QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_REQUEST_BEEP)
                }
                itemReleased()
                root.btnClicked()
            }
        }
        onExited: { mousePressed = false; mousePresseLong = false }
    }

    Connections {
        target: AppStandbyClockModel
        onCancelTouch: { mousePressed = false }
    }

    states: [
        State { name: "norm" },
        State { name: "focus" },
        State { name: "press" }
    ]
}
EOF

  # 2. Material 3 Avatar Ring & Profile Item (QHMI_ProfileImage.qml)
  cat > "$D/sbc/QHMI_ProfileImage.qml" <<'EOF'
import QtQuick 2.0
import QtGraphicalEffects 1.0
import HMIEVENTS 1.0
import APPENUMS  1.0
import "../components"
import "../components/common"

Item {
    id: pfRoot
    property string pfImage: ""
    property int itemIndex: 0
    property bool isImageLocal: ((pfImage === "Image02") || (pfImage === "Image03") || (pfImage === "Image04") || (pfImage === "Image05") || (pfImage === "Image06") ||
                                 (pfImage === "Image07") || (pfImage === "Image08") || (pfImage === "Image09") || (pfImage === "Image10") || (pfImage === "Image11") || (pfImage === "Image12") || (pfImage === ""))
    property alias driverName: txtName.text
    property bool isFocus: false
    property bool itemPressed: false
    property bool isItemDimmed: false
    signal buttonClicked()
    signal buttonRealeased()
    signal buttonCanceled()
    signal buttonPressed()
    signal buttonPressedAndHold()

    width: isFocus ? 195 : 104
    height: isFocus ? 195 : 104

    // Material 3 tonal halo behind active/pressed avatar
    Rectangle {
        anchors.centerIn: parent
        width: pfRoot.isFocus ? 178 : 102
        height: width
        radius: width / 2
        color: pfRoot.itemPressed ? "#3064B5F6" : (pfRoot.isFocus ? "#2264B5F6" : "#12FFFFFF")
        border.color: pfRoot.isFocus ? (pfRoot.itemIndex === 1 ? "#EF9A9A" : "#64B5F6") : "#26FFFFFF"
        border.width: pfRoot.isFocus ? 3 : 1
    }

    Item {
        id: imgUser
        width: pfRoot.isFocus ? 156 : 92
        height: pfRoot.isFocus ? 156 : 92
        anchors.centerIn: parent

        QThemeImage {
            id: imgShow
            anchors.fill: parent
            visible: isImageLocal
            sourceSize: Qt.size(parent.width, parent.height)
            smooth: true
            cache: false
            anchors.centerIn: parent
            themeSource: {
                if (!isImageLocal) return pfImage
                if (pfRoot.isFocus) {
                    switch (pfImage) {
                    case "Image02": return ImagesModel.pro_ic_detailinfo_01_02
                    case "Image03": return ImagesModel.pro_ic_detailinfo_01_03
                    case "Image04": return ImagesModel.pro_ic_detailinfo_01_04
                    case "Image05": return ImagesModel.pro_ic_detailinfo_01_05
                    case "Image06": return ImagesModel.pro_ic_detailinfo_01_06
                    case "Image07": return ImagesModel.pro_ic_detailinfo_01_07
                    case "Image08": return ImagesModel.pro_ic_detailinfo_01_08
                    case "Image09": return ImagesModel.pro_ic_detailinfo_01_09
                    case "Image10": return ImagesModel.pro_ic_detailinfo_01_10
                    case "Image11": return ImagesModel.pro_ic_detailinfo_01_11
                    case "Image12": return ImagesModel.pro_ic_detailinfo_01_12
                    default:
                        switch (itemIndex) {
                        case 0: return ImagesModel.pro_ic_detailinfo_01_02
                        case 1: return ImagesModel.pro_ic_detailinfo_01_03
                        default: return ImagesModel.pro_ic_detailinfo_01_04
                        }
                    }
                } else {
                    switch (pfImage) {
                    case "Image02": return ImagesModel.pro_ic_detailinfo_02_02
                    case "Image03": return ImagesModel.pro_ic_detailinfo_02_03
                    case "Image04": return ImagesModel.pro_ic_detailinfo_02_04
                    case "Image05": return ImagesModel.pro_ic_detailinfo_02_05
                    case "Image06": return ImagesModel.pro_ic_detailinfo_02_06
                    case "Image07": return ImagesModel.pro_ic_detailinfo_02_07
                    case "Image08": return ImagesModel.pro_ic_detailinfo_02_08
                    case "Image09": return ImagesModel.pro_ic_detailinfo_02_09
                    case "Image10": return ImagesModel.pro_ic_detailinfo_02_10
                    case "Image11": return ImagesModel.pro_ic_detailinfo_02_11
                    case "Image12": return ImagesModel.pro_ic_detailinfo_02_12
                    default:
                        switch (itemIndex) {
                        case 0: return ImagesModel.pro_ic_detailinfo_02_02
                        case 1: return ImagesModel.pro_ic_detailinfo_02_03
                        default: return ImagesModel.pro_ic_detailinfo_02_04
                        }
                    }
                }
            }
        }

        Connections {
            target: AppStandbyClockModel.modelProfile
            onNotifyImageCcsChanged: {
                if (!isImageLocal) {
                    imgShow.themeSource = ""
                    imgShow.themeSource = Qt.binding(function() { return pfImage })
                }
            }
        }

        Rectangle {
            id: mask
            width: pfRoot.isFocus ? 156 : 92
            height: pfRoot.isFocus ? 156 : 92
            color: "black"
            visible: false
            radius: width / 2
        }

        OpacityMask {
            visible: !isImageLocal
            anchors.fill: imgShow
            source: imgShow
            maskSource: mask
        }
    }

    opacity: isItemDimmed ? 0.42 : 1.0

    QText {
        id: txtName
        anchors.verticalCenter: parent.top
        anchors.verticalCenterOffset: pfRoot.isFocus ? 232 : 122
        anchors.horizontalCenter: parent.horizontalCenter
        width: 314
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font.bold: pfRoot.isFocus
        color: pfRoot.isItemDimmed ? "#5A6577" : (pfRoot.isFocus ? "#90CAF9" : "#C5D0E0")
        font.pixelSize: pfRoot.isFocus ? 34 : 28
        horizontalAlignment: Text.AlignHCenter
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        onPressed: { itemPressed = true; buttonPressed() }
        onExited: { itemPressed = false }
        onClicked: {
            if (!isDimmed) {
                QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_REQUEST_BEEP)
                if (itemPressed) buttonRealeased()
            }
        }
    }
}
EOF

  # 3. Material 3 Profile Welcome & User-Switch Screen ("Guten Morgen, Emre")
  # IMPORTANT: Must contain `id: idButtonConfirm` and EXACTLY ONE `^}` at column 0 (last line)
  # so modules/startup-confirm/arm.sh can append its auto-confirm Timer cleanly!
  cat > "$D/sbc/Screen_AppStandbyClock_Confirm_Profile.qml" <<'EOF'
import QtQuick                  2.0
import HMIEVENTS                1.0
import APPENUMS                 1.0
import "components"
import "components/common"

QRootScreen {
    id: root
    visible: true

    property bool isWideScreen: AppStandbyClockModel.wideScreen
    property bool isDriving: AppStandbyClockModel.drivingRestriction
    property bool isDimmed: (AppStandbyClockModel.drivingRestriction
                             || AppStandbyClockModel.voiceMemoStatus === APPENUMS.E_VOICEMEMO_RECORDING
                             || AppStandbyClockModel.driverTalkStatus === 1
                             || AppStandbyClockModel.isCalling)
    property bool isPressedConfirm: false
    property bool isCalling: AppStandbyClockModel.isCalling
    property int greetTick: 0
    property real msgRand: Math.random()

    onVisibleChanged: {
        if (visible) msgRand = Math.random()
    }

    function resolveHour24() {
        var _t = greetTick
        if (AppStandbyClockModel.timeValid) {
            var h = Number(AppStandbyClockModel.time[2])
            if (AppStandbyClockModel.isTimeFormat12) {
                var ap = AppStandbyClockModel.time[6]
                if (ap === APPENUMS.E_CLOCK_FORMAT_PM && h < 12) h += 12
                else if (ap === APPENUMS.E_CLOCK_FORMAT_AM && h === 12) h = 0
            }
            if (!isNaN(h) && h >= 0 && h <= 23) return h
        }
        var dh = (new Date()).getHours()
        return (!isNaN(dh) && dh >= 0 && dh <= 23) ? dh : 12
    }

    function resolveIsWeekend() {
        var _t = greetTick
        if (AppStandbyClockModel.timeValid) {
            var d = Number(AppStandbyClockModel.time[3])
            var mo = Number(AppStandbyClockModel.time[4])
            var y = Number(AppStandbyClockModel.time[5])
            if (!isNaN(d) && !isNaN(mo) && !isNaN(y) && d >= 1 && d <= 31 && mo >= 1 && mo <= 12 && y > 0) {
                if (y < 100) y += 2000
                var wd = (new Date(y, mo - 1, d)).getDay()
                return (wd === 0 || wd === 6)
            }
        }
        var nowWd = (new Date()).getDay()
        return (nowWd === 0 || nowWd === 6)
    }

    function resolveSlot() {
        var h = resolveHour24()
        if (h >= 5 && h < 7) return "early"
        if (h >= 7 && h < 10) return resolveIsWeekend() ? "midday" : "morning"
        if (h >= 10 && h < 14) return "midday"
        if (h >= 14 && h < 18) return "afternoon"
        if (h >= 18 && h < 22) return "evening"
        return "night"
    }

    function greetingTitle() {
        var s = resolveSlot()
        var name = activeUserName()
        if (s === "early" || s === "morning") return "Guten Morgen, " + name + "."
        if (s === "midday") return "Hallo, " + name + "."
        if (s === "afternoon") return "Guten Nachmittag, " + name + "."
        if (s === "evening") return "Guten Abend, " + name + "."
        return "Noch wach, " + name + "?"
    }

    function greetingSubline() {
        var s = resolveSlot()
        var pool = []
        if (s === "early") {
            pool = [
                "Noch vor dem großen Wahnsinn unterwegs. Genieß die paar ruhigen Minuten, bevor die Straßen gleich komplett überlaufen.",
                "Draußen läuft alles noch auf Sparflamme. Perfekter Moment, um ganz entspannt warmzufahren und sauber in den Tag zu kommen.",
                "So früh auf der Straße hat einfach einen eigenen Vibe. Kein Gedränge, kein Gehetze, einfach rollen lassen."
            ]
        } else if (s === "morning") {
            pool = [
                "Draußen kämpfen gerade alle ums Überleben im Morgenverkehr. Du hast Musik, Ruhe und null Grund, dir diesen Stress anzutun.",
                "Die ganzen Pendler sind schon wieder auf 180. Bleib entspannt auf deiner Spur und lass sie ihren Puls alleine hochjagen.",
                "Volle Straßen, halbwache Leute - beste Kombination, um einfach die Anlage aufzudrehen und im eigenen Film zu bleiben.",
                "Egal wie zäh es da draußen gerade läuft, hier drin bestimmst du das Tempo und die Stimmung."
            ]
        } else if (s === "midday") {
            pool = [
                "Der erste große Trubel hat sich endlich gelegt. Perfekte Zeit, um ohne Hektik sauber deine Kilometer abzureißen.",
                "Mitten am Tag, klarer Kopf, gute Playlist. Mehr brauchst du für eine entspannte Fahrt eigentlich nicht.",
                "Alles läuft im normalen Takt. Einsteigen, durchatmen und den ganzen Lärm einfach draußen vor der Tür lassen.",
                "Kein Morgenstress mehr, noch kein Nachmittagschaos - genau das richtige Fenster zum Fahren."
            ]
        } else if (s === "afternoon") {
            pool = [
                "Die Straßen ziehen wieder an, aber das muss dich nicht jucken. Gute Musik rein, Fokus nach vorn und einfach laufen lassen.",
                "Jetzt kommen wieder die ganzen Spezialisten aus ihren Löchern. Dreh den Sound ein Stück hoch und lass sie entspannt vorbeiziehen.",
                "Draußen wird es wieder unruhiger, hier drin bleiben Temperatur, Sound und Vibe genau auf Punkt.",
                "Perfekte Zeit, um einfach mal rauszukommen und den Kopf frei zu kriegen. Alles andere kann warten, bis du wieder parkst."
            ]
        } else if (s === "evening") {
            pool = [
                "Der große Tageslärm lässt langsam nach. Ab jetzt geht es nicht mehr ums bloße Ankommen, sondern einfach um die Fahrt.",
                "Der Tag ist so gut wie durch und die Zeit gehört wieder komplett dir. Lehn dich zurück und genieß die Runde.",
                "Kein Termindruck mehr, kein Gehetze. Einfach die richtige Playlist anwerfen und sauber in den Abend rollen.",
                "Egal ob noch kurz irgendwo hin oder einfach nur eine Runde drehen - ab hier läuft alles auf entspannt."
            ]
        } else {
            pool = [
                "Endlich die Uhrzeit, für die Autos eigentlich gebaut wurden. Leere Straßen, freier Kopf und null Idioten weit und breit.",
                "Die halbe Stadt pennt schon und der Asphalt gehört fast nur dir. Lautstärke hoch, Gedanken auf Standby.",
                "Nachts wirkt der Sound sauberer, jede Straße entspannter und niemand hängt dir sinnlos auf der Stoßstange. Gute Fahrt.",
                "Kein Verkehr, keine Hektik, nur Straßenlaternen und der nächste Track. Wenn du jetzt fährst, dann richtig."
            ]
        }
        var idx = Math.floor(msgRand * pool.length) % pool.length
        return pool[idx >= 0 ? idx : 0]
    }

    function activeUserName() {
        if (guest.isFocus) {
            return guest.driverName !== "" ? guest.driverName : "Gast"
        }
        if (drv2.isFocus) {
            var n2 = AppStandbyClockModel.modelProfile.driver2
            if (n2 !== "" && n2 !== "Driver 2" && n2 !== "Fahrer 2" && n2 !== TranslationModel.STR_PROFILE_WC_DRIVER2) return n2
            return drv2.driverName !== "" ? drv2.driverName : "Fahrer 2"
        }
        var n1 = AppStandbyClockModel.modelProfile.driver1
        if (n1 !== "" && n1 !== "Driver 1" && n1 !== "Fahrer 1" && n1 !== TranslationModel.STR_PROFILE_WC_DRIVER1) return n1
        return "Emre"
    }

    function clockBadgeText() {
        var _t = greetTick
        if (!AppStandbyClockModel.timeValid) return "Hyundai i30 · 1.6 CRDi"
        var h = Number(AppStandbyClockModel.time[2])
        var m = Number(AppStandbyClockModel.time[1])
        var d = Number(AppStandbyClockModel.time[3])
        var mo = Number(AppStandbyClockModel.time[4])
        if (isNaN(h) || isNaN(m)) return "Hyundai i30 · 1.6 CRDi"
        var hs = (h < 10 && !AppStandbyClockModel.isTimeFormat12 ? "0" : "") + h
        var ms = (m < 10 ? "0" : "") + m
        var ds = (!isNaN(d) && d > 0 && !isNaN(mo) && mo > 0) ? ("  ·  " + (d < 10 ? "0" : "") + d + "." + (mo < 10 ? "0" : "") + mo + ".") : ""
        return hs + ":" + ms + ds
    }

    Timer {
        interval: 1000; running: root.visible; repeat: true
        onTriggered: root.greetTick = (root.greetTick + 1) % 3600
    }

    // Material 3 dark canvas
    Rectangle {
        id: idStandbyBackground
        x: 0; y: 0
        width: isWideScreen ? 1920 : 1280
        height: 720
        color: "#0B0E14"
    }

    Item {
        id: bg
        x: 16; y: 96
        width: isWideScreen ? 1888 : 1248
        height: 608
    }

    // Left Material 3 Profile Selector Card
    Rectangle {
        id: userProfileArea
        height: 608
        width: isWideScreen ? 436 : 396
        anchors.top: bg.top
        anchors.left: bg.left
        radius: 28
        color: "#131822"
        border.color: "#24FFFFFF"
        border.width: 1

        QHMI_ProfileImage {
            id: drv1
            anchors.top: parent.top
            anchors.topMargin: getDrv1Offset()
            anchors.horizontalCenter: parent.horizontalCenter
            pfImage: AppStandbyClockModel.modelProfile.drv1Image
            itemIndex: 0
            driverName: (AppStandbyClockModel.modelProfile.driver1 !== "" && AppStandbyClockModel.modelProfile.driver1 !== "Driver 1" && AppStandbyClockModel.modelProfile.driver1 !== "Fahrer 1") ? AppStandbyClockModel.modelProfile.driver1 : "Emre"
            isItemDimmed: isDimmed && !drv1.isFocus
            onButtonRealeased: {
                if (!AppStandbyClockEngine.isTransitionTime()) {
                    AppStandbyClockEngine.restartTimerGeneral()
                    if (!drv1.isFocus) {
                        AppStandbyClockModel.modelProfile.cacheDrv = APPENUMS.E_DRIVER1_PROFILE_ID
                        AppStandbyClockModel.modelProfile.crtDriver = APPENUMS.E_DRIVER1_PROFILE_ID
                        AppStandbyClockModel.sendVcrmWithKey("onFocusChanged", 1)
                    }
                    if (drv2.isFocus) drv2.isFocus = false
                    if (guest.isFocus) guest.isFocus = false
                    drv1.isFocus = true
                }
            }
        }

        QHMI_ProfileImage {
            id: drv2
            anchors.top: drv1.top
            anchors.topMargin: getDrv2Offset()
            anchors.horizontalCenter: parent.horizontalCenter
            pfImage: AppStandbyClockModel.modelProfile.drv2Image
            itemIndex: 1
            driverName: (AppStandbyClockModel.modelProfile.driver2 !== "") ? AppStandbyClockModel.modelProfile.driver2 : TranslationModel.STR_PROFILE_WC_DRIVER2
            isItemDimmed: isDimmed && !drv2.isFocus
            onButtonRealeased: {
                if (!AppStandbyClockEngine.isTransitionTime()) {
                    AppStandbyClockEngine.restartTimerGeneral()
                    if (!drv2.isFocus) {
                        AppStandbyClockModel.modelProfile.cacheDrv = APPENUMS.E_DRIVER2_PROFILE_ID
                        AppStandbyClockModel.modelProfile.crtDriver = APPENUMS.E_DRIVER2_PROFILE_ID
                        AppStandbyClockModel.sendVcrmWithKey("onFocusChanged", 1)
                    }
                    if (drv1.isFocus) drv1.isFocus = false
                    if (guest.isFocus) guest.isFocus = false
                    drv2.isFocus = true
                }
            }
        }

        QHMI_ProfileImage {
            id: guest
            anchors.top: drv2.top
            anchors.topMargin: getGuestOffset()
            anchors.horizontalCenter: parent.horizontalCenter
            pfImage: "Image04"
            itemIndex: 2
            driverName: TranslationModel.STR_PROFILE_WC_GUEST
            isItemDimmed: isDimmed && !guest.isFocus
            onButtonRealeased: {
                if (!AppStandbyClockEngine.isTransitionTime()) {
                    AppStandbyClockEngine.restartTimerGeneral()
                    if (!guest.isFocus) {
                        AppStandbyClockModel.modelProfile.cacheDrv = APPENUMS.E_GUEST_PROFILE_ID
                        AppStandbyClockModel.modelProfile.crtDriver = APPENUMS.E_GUEST_PROFILE_ID
                        AppStandbyClockModel.sendVcrmWithKey("onFocusChanged", 1)
                    }
                    if (drv1.isFocus) drv1.isFocus = false
                    if (drv2.isFocus) drv2.isFocus = false
                    guest.isFocus = true
                }
            }
        }

        Connections {
            target: AppStandbyClockModel
            onConfirmIsStartChanged: { isPressedConfirm = true }
            onDrivingRestrictionChanged: {
                if (AppStandbyClockModel.drivingRestriction && (AppStandbyClockModel.appIDFromAppMainFront === 10) && !isPressedConfirm) {
                    if (AppStandbyClockModel.modelProfile.firstDriverID !== AppStandbyClockModel.modelProfile.crtDriver) {
                        AppStandbyClockModel.modelProfile.cacheDrv = AppStandbyClockModel.modelProfile.firstDriverID
                        AppStandbyClockModel.modelProfile.crtDriver = AppStandbyClockModel.modelProfile.firstDriverID
                        AppStandbyClockModel.sendVcrmWithKey("onFocusChanged", 6)
                        AppStandbyClockModel.sendVcrmWithKey("onForcedFocusRestoration")
                        if (drv1.isFocus) drv1.isFocus = false
                        if (drv2.isFocus) drv2.isFocus = false
                        if (guest.isFocus) guest.isFocus = false
                        switch (AppStandbyClockModel.modelProfile.firstDriverID) {
                        case APPENUMS.E_DRIVER1_PROFILE_ID: drv1.isFocus = true; break
                        case APPENUMS.E_DRIVER2_PROFILE_ID: drv2.isFocus = true; break
                        default: guest.isFocus = true
                        }
                        if (AppStandbyClockModel.currentPopupID == 4) {
                            AppStandbyClockModel.varTempIndexLang = -1
                            QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_POPUP_FEEDBACK_CANCEL)
                        }
                        QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_SHOW_POPUP_NOTI_DRIVING_LOCK_FOCUSCHANGE)
                        AppStandbyClockEngine.restartTimerGeneral()
                    }
                }
            }
            onIsCallingChanged: {
                if (AppStandbyClockModel.isCalling && (AppStandbyClockModel.appIDFromAppMainFront === 10) && !isPressedConfirm) {
                    if (AppStandbyClockModel.modelProfile.firstDriverID !== AppStandbyClockModel.modelProfile.crtDriver) {
                        AppStandbyClockModel.modelProfile.cacheDrv = AppStandbyClockModel.modelProfile.firstDriverID
                        AppStandbyClockModel.modelProfile.crtDriver = AppStandbyClockModel.modelProfile.firstDriverID
                        if (drv1.isFocus) drv1.isFocus = false
                        if (drv2.isFocus) drv2.isFocus = false
                        if (guest.isFocus) guest.isFocus = false
                        switch (AppStandbyClockModel.modelProfile.firstDriverID) {
                        case APPENUMS.E_DRIVER1_PROFILE_ID: drv1.isFocus = true; break
                        case APPENUMS.E_DRIVER2_PROFILE_ID: drv2.isFocus = true; break
                        default: guest.isFocus = true
                        }
                        if (AppStandbyClockModel.currentPopupID == 4) {
                            AppStandbyClockModel.varTempIndexLang = -1
                            QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_POPUP_FEEDBACK_CANCEL)
                        }
                        AppStandbyClockEngine.restartTimerGeneral()
                    }
                }
            }
        }
    }

    // Right Material 3 Welcome Hero Card
    Rectangle {
        id: txtArea
        width: isWideScreen ? 1436 : 836
        height: 608
        anchors.top: bg.top
        anchors.right: bg.right
        radius: 28
        color: "#141A24"
        border.color: "#24FFFFFF"
        border.width: 1

        // Subtle Material top accent pill (status + live clock)
        Rectangle {
            id: statusChip
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 56
            height: 44
            radius: 22
            width: chipRow.width + 36
            color: AppStandbyClockModel.enableBtn ? "#1E5BD17A" : "#1E64B5F6"
            border.color: AppStandbyClockModel.enableBtn ? "#4A5BD17A" : "#4A64B5F6"
            border.width: 1

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    width: 10; height: 10; radius: 5
                    anchors.verticalCenter: parent.verticalCenter
                    color: AppStandbyClockModel.enableBtn ? "#5BD17A" : "#64B5F6"
                }

                QText {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 21
                    color: AppStandbyClockModel.enableBtn ? "#A8F0BC" : "#B3D9FF"
                    text: root.clockBadgeText() + "  ·  " + (AppStandbyClockModel.enableBtn ? "Bereit" : "System startet…")
                }
            }
        }

        // Centered Big Time-of-Day Greeting + Randomized Pool Subline
        Column {
            id: txtDrive
            width: parent.width - 96
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -24
            spacing: 24

            QText {
                id: txtDriveSafely
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                font.pixelSize: isWideScreen ? 68 : 48
                font.bold: true
                color: "#F4F7FC"
                text: root.greetingTitle()
            }

            QText {
                width: Math.min(parent.width, isWideScreen ? 1080 : 720)
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                lineHeight: 1.32
                font.pixelSize: isWideScreen ? 27 : 22
                color: "#99AAC2"
                text: root.greetingSubline()
            }
        }

        /* Confirm button (Primary Material 3 Filled Pill — exact left slot preserved for auto-confirm) */
        QHMI_ToggleButton {
            id: idButtonConfirm
            isPrimary: true
            width: (parent.width - 52) / 2
            height: 78
            heightTopMultiple: 1.5
            anchors {
                left: parent.left
                leftMargin: 18
                bottom: parent.bottom
                bottomMargin: 18
            }
            label: TranslationModel.STR_PROFILE_WC_CONFIRM
            labelSize: 34
            labelBold: true
            focus: false
            enabled: AppStandbyClockModel.enableBtn
            onBtnClicked: {
                if (isDriving) {
                    if (AppStandbyClockModel.modelProfile.crtDriver !== AppStandbyClockModel.modelProfile.firstDriverID) {
                        QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_SHOW_POPUP_DRIVING_LOCKOUT)
                        return
                    }
                }
                if (isCalling) {
                    if (AppStandbyClockModel.modelProfile.crtDriver !== AppStandbyClockModel.modelProfile.firstDriverID) {
                        return
                    }
                }
                isPressedConfirm = true
                QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_CONFIRMSCREEN_BUTTON_CONFIRM_CLICKED)
            }
        }

        /* Language button (Secondary Material 3 Tonal Pill) */
        QHMI_ToggleButton {
            id: idButtonLanguage
            isPrimary: false
            width: (parent.width - 52) / 2
            height: 78
            heightTopMultiple: 1.5
            anchors {
                right: parent.right
                rightMargin: 18
                bottom: parent.bottom
                bottomMargin: 18
            }
            label: TranslationModel.STR_PROFILE_WC_LANGUAGE
            labelSize: 32
            labelBold: false
            focus: false
            enabled: AppStandbyClockModel.enableBtn
            onBtnClicked: {
                QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_CONFIRMSCREEN_BUTTON_LANGUAGE_CLICKED)
            }
        }
    }

    Connections {
        target: AppStandbyClockModel.modelProfile
        onCrtDriverChanged: {
            if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_GUEST_PROFILE_ID) {
                guest.isFocus = true; drv1.isFocus = false; drv2.isFocus = false
            } else if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_DRIVER1_PROFILE_ID) {
                drv1.isFocus = true; guest.isFocus = false; drv2.isFocus = false
            } else if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_DRIVER2_PROFILE_ID) {
                drv2.isFocus = true; guest.isFocus = false; drv1.isFocus = false
            }
        }
        onDriver1Changed: { drv1.pfImage = AppStandbyClockModel.modelProfile.drv1Image }
        onDriver2Changed: { drv2.pfImage = AppStandbyClockModel.modelProfile.drv2Image }
    }

    Component.onCompleted: {
        if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_GUEST_PROFILE_ID) guest.isFocus = true
        else if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_DRIVER1_PROFILE_ID) drv1.isFocus = true
        else if (AppStandbyClockModel.modelProfile.crtDriver === APPENUMS.E_DRIVER2_PROFILE_ID) drv2.isFocus = true
        else if (AppStandbyClockModel.modelProfile.crtDriver === -1) {
            if (AppStandbyClockModel.modelProfile.firstDriverID === APPENUMS.E_GUEST_PROFILE_ID) guest.isFocus = true
            else if (AppStandbyClockModel.modelProfile.firstDriverID === APPENUMS.E_DRIVER1_PROFILE_ID) drv1.isFocus = true
            else if (AppStandbyClockModel.modelProfile.firstDriverID === APPENUMS.E_DRIVER2_PROFILE_ID) drv2.isFocus = true
        }
    }

    function getDrv1Offset() { return 22 }
    function getDrv2Offset() { return drv1.isFocus ? 282 : 150 }
    function getGuestOffset() { return drv2.isFocus ? 282 : 150 }
}
EOF

  # 4. Material 3 Non-Profile Confirm Screen fallback (Screen_AppStandbyClock_Confirm.qml)
  # Also strictly ONE `^}` at column 0 and `id: idButtonConfirm`!
  cat > "$D/sbc/Screen_AppStandbyClock_Confirm.qml" <<'EOF'
import QtQuick                  2.0
import HMIEVENTS                1.0
import APPENUMS                 1.0
import "components"
import "components/common"

QRootScreen {
    id: root
    visible: true

    property bool isWideScreen: AppStandbyClockModel.wideScreen
    property int greetTick: 0
    property real msgRand: Math.random()

    onVisibleChanged: {
        if (visible) msgRand = Math.random()
    }

    function resolveHour24() {
        var _t = greetTick
        if (AppStandbyClockModel.timeValid) {
            var h = Number(AppStandbyClockModel.time[2])
            if (AppStandbyClockModel.isTimeFormat12) {
                var ap = AppStandbyClockModel.time[6]
                if (ap === APPENUMS.E_CLOCK_FORMAT_PM && h < 12) h += 12
                else if (ap === APPENUMS.E_CLOCK_FORMAT_AM && h === 12) h = 0
            }
            if (!isNaN(h) && h >= 0 && h <= 23) return h
        }
        var dh = (new Date()).getHours()
        return (!isNaN(dh) && dh >= 0 && dh <= 23) ? dh : 12
    }

    function resolveIsWeekend() {
        var _t = greetTick
        if (AppStandbyClockModel.timeValid) {
            var d = Number(AppStandbyClockModel.time[3])
            var mo = Number(AppStandbyClockModel.time[4])
            var y = Number(AppStandbyClockModel.time[5])
            if (!isNaN(d) && !isNaN(mo) && !isNaN(y) && d >= 1 && d <= 31 && mo >= 1 && mo <= 12 && y > 0) {
                if (y < 100) y += 2000
                var wd = (new Date(y, mo - 1, d)).getDay()
                return (wd === 0 || wd === 6)
            }
        }
        var nowWd = (new Date()).getDay()
        return (nowWd === 0 || nowWd === 6)
    }

    function resolveSlot() {
        var h = resolveHour24()
        if (h >= 5 && h < 7) return "early"
        if (h >= 7 && h < 10) return resolveIsWeekend() ? "midday" : "morning"
        if (h >= 10 && h < 14) return "midday"
        if (h >= 14 && h < 18) return "afternoon"
        if (h >= 18 && h < 22) return "evening"
        return "night"
    }

    function greetingTitle() {
        var s = resolveSlot()
        if (s === "early" || s === "morning") return "Guten Morgen, Emre."
        if (s === "midday") return "Hallo, Emre."
        if (s === "afternoon") return "Guten Nachmittag, Emre."
        if (s === "evening") return "Guten Abend, Emre."
        return "Noch wach, Emre?"
    }

    function greetingSubline() {
        var s = resolveSlot()
        var pool = []
        if (s === "early") {
            pool = [
                "Noch vor dem großen Wahnsinn unterwegs. Genieß die paar ruhigen Minuten, bevor die Straßen gleich komplett überlaufen.",
                "Draußen läuft alles noch auf Sparflamme. Perfekter Moment, um ganz entspannt warmzufahren und sauber in den Tag zu kommen.",
                "So früh auf der Straße hat einfach einen eigenen Vibe. Kein Gedränge, kein Gehetze, einfach rollen lassen."
            ]
        } else if (s === "morning") {
            pool = [
                "Draußen kämpfen gerade alle ums Überleben im Morgenverkehr. Du hast Musik, Ruhe und null Grund, dir diesen Stress anzutun.",
                "Die ganzen Pendler sind schon wieder auf 180. Bleib entspannt auf deiner Spur und lass sie ihren Puls alleine hochjagen.",
                "Volle Straßen, halbwache Leute - beste Kombination, um einfach die Anlage aufzudrehen und im eigenen Film zu bleiben.",
                "Egal wie zäh es da draußen gerade läuft, hier drin bestimmst du das Tempo und die Stimmung."
            ]
        } else if (s === "midday") {
            pool = [
                "Der erste große Trubel hat sich endlich gelegt. Perfekte Zeit, um ohne Hektik sauber deine Kilometer abzureißen.",
                "Mitten am Tag, klarer Kopf, gute Playlist. Mehr brauchst du für eine entspannte Fahrt eigentlich nicht.",
                "Alles läuft im normalen Takt. Einsteigen, durchatmen und den ganzen Lärm einfach draußen vor der Tür lassen.",
                "Kein Morgenstress mehr, noch kein Nachmittagschaos - genau das richtige Fenster zum Fahren."
            ]
        } else if (s === "afternoon") {
            pool = [
                "Die Straßen ziehen wieder an, aber das muss dich nicht jucken. Gute Musik rein, Fokus nach vorn und einfach laufen lassen.",
                "Jetzt kommen wieder die ganzen Spezialisten aus ihren Löchern. Dreh den Sound ein Stück hoch und lass sie entspannt vorbeiziehen.",
                "Draußen wird es wieder unruhiger, hier drin bleiben Temperatur, Sound und Vibe genau auf Punkt.",
                "Perfekte Zeit, um einfach mal rauszukommen und den Kopf frei zu kriegen. Alles andere kann warten, bis du wieder parkst."
            ]
        } else if (s === "evening") {
            pool = [
                "Der große Tageslärm lässt langsam nach. Ab jetzt geht es nicht mehr ums bloße Ankommen, sondern einfach um die Fahrt.",
                "Der Tag ist so gut wie durch und die Zeit gehört wieder komplett dir. Lehn dich zurück und genieß die Runde.",
                "Kein Termindruck mehr, kein Gehetze. Einfach die richtige Playlist anwerfen und sauber in den Abend rollen.",
                "Egal ob noch kurz irgendwo hin oder einfach nur eine Runde drehen - ab hier läuft alles auf entspannt."
            ]
        } else {
            pool = [
                "Endlich die Uhrzeit, für die Autos eigentlich gebaut wurden. Leere Straßen, freier Kopf und null Idioten weit und breit.",
                "Die halbe Stadt pennt schon und der Asphalt gehört fast nur dir. Lautstärke hoch, Gedanken auf Standby.",
                "Nachts wirkt der Sound sauberer, jede Straße entspannter und niemand hängt dir sinnlos auf der Stoßstange. Gute Fahrt.",
                "Kein Verkehr, keine Hektik, nur Straßenlaternen und der nächste Track. Wenn du jetzt fährst, dann richtig."
            ]
        }
        var idx = Math.floor(msgRand * pool.length) % pool.length
        return pool[idx >= 0 ? idx : 0]
    }

    Timer {
        interval: 1000; running: root.visible; repeat: true
        onTriggered: root.greetTick = (root.greetTick + 1) % 3600
    }

    Rectangle {
        id: idStandbyBackground
        x: 0; y: 0
        width: isWideScreen ? 1920 : 1280
        height: 720
        color: "#0B0E14"
    }

    Rectangle {
        id: bg
        y: 96; x: 16
        width: isWideScreen ? 1888 : 1248
        height: 608
        radius: 28
        color: "#141A24"
        border.color: "#24FFFFFF"
        border.width: 1

        Column {
            width: parent.width - 96
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -26
            spacing: 24

            QText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                font.pixelSize: isWideScreen ? 70 : 50
                font.bold: true
                color: "#F4F7FC"
                text: root.greetingTitle()
            }

            QText {
                width: Math.min(parent.width, isWideScreen ? 1240 : 880)
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                lineHeight: 1.32
                font.pixelSize: isWideScreen ? 27 : 22
                color: "#99AAC2"
                text: root.greetingSubline()
            }
        }

        QHMI_ToggleButton {
            id: idButtonConfirm
            isPrimary: true
            width: (parent.width - 56) / 2
            height: 78
            heightTopMultiple: 1.5
            anchors.left: parent.left; anchors.leftMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            label: TranslationModel.STR_HOME_AGREEMENT
            labelSize: 34
            labelBold: true
            focus: false
            enabled: AppStandbyClockModel.enableBtn
            onBtnClicked: {
                QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_CONFIRMSCREEN_BUTTON_CONFIRM_CLICKED)
            }
        }

        QHMI_ToggleButton {
            id: idButtonLanguage
            isPrimary: false
            width: (parent.width - 56) / 2
            height: 78
            heightTopMultiple: 1.5
            anchors.right: parent.right; anchors.rightMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            label: TranslationModel.STR_HOME_LANGUAGE
            labelSize: 32
            labelBold: false
            focus: false
            enabled: AppStandbyClockModel.enableBtn
            onBtnClicked: {
                QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_CONFIRMSCREEN_BUTTON_LANGUAGE_CLICKED)
            }
        }
    }
}
EOF

  # 5. Material You / Pixel Lockscreen Standby Digital Clock (Screen_AppStandbyClock_Digital.qml)
  cat > "$D/sbc/Screen_AppStandbyClock_Digital.qml" <<'EOF'
import QtQuick              2.0
import HMIEVENTS            1.0
import APPENUMS             1.0
import "components"
import "components/common"

QRootScreen {
    id: root
    property bool isWideScreen: AppStandbyClockModel.wideScreen
    property bool isPowerOff: AppStandbyClockModel.getLastState() === 4

    x: ConstantModel.STANDBY_X
    y: ConstantModel.STANDBY_Y
    width: isWideScreen ? ConstantModel.SCREEN_BOOT_WIDE_WIDTH : ConstantModel.SCREEN_BOOT_WIDTH
    height: isWideScreen ? ConstantModel.SCREEN_BOOT_WIDE_HEIGHT : ConstantModel.SCREEN_BOOT_HEIGHT

    property var secondVal: AppStandbyClockModel.time[0]
    property var minuteVal: AppStandbyClockModel.time[1]
    property var hourVal: AppStandbyClockModel.time[2]
    property var ampmVal: AppStandbyClockModel.time[6]
    property string hour1FE: "0"
    property string hour2FE: "0"
    property string min1FE: "0"
    property string min2FE: "0"
    property string carStatusLine: ""

    onSecondValChanged: updateTime()
    onMinuteValChanged: updateTime()
    onHourValChanged: updateTime()

    function updateTime() {
        if (AppStandbyClockModel.timeValid) {
            var crtMinute = AppStandbyClockModel.time[1]
            var crtHour = AppStandbyClockModel.time[2]
            calendar.day = AppStandbyClockModel.time[3]
            calendar.month = AppStandbyClockModel.time[4]
            calendar.year = AppStandbyClockModel.time[5]

            var tmpHr = crtHour.toString()
            var tmpMn = crtMinute.toString()
            var tmpHr1, tmpHr2, tmpMn1, tmpMn2

            if (AppStandbyClockModel.isTimeFormat12) {
                ampmValid.visible = true
                if (crtHour < 10) { tmpHr1 = ""; tmpHr2 = tmpHr.substring(0, 1) }
                else { tmpHr1 = tmpHr.substring(0, 1); tmpHr2 = tmpHr.substring(1, 2) }
            } else {
                ampmValid.visible = false
                if (crtHour < 10) { tmpHr1 = "0"; tmpHr2 = tmpHr.substring(0, 1) }
                else { tmpHr1 = tmpHr.substring(0, 1); tmpHr2 = tmpHr.substring(1, 2) }
            }
            if (crtMinute < 10) { tmpMn1 = "0"; tmpMn2 = tmpMn.substring(0, 1) }
            else { tmpMn1 = tmpMn.substring(0, 1); tmpMn2 = tmpMn.substring(1, 2) }

            minus1_Valid.text = (crtHour > 0 && crtHour < 10 && AppStandbyClockModel.isTimeFormat12) ? "" : tmpHr1
            minus2_Valid.text = tmpHr2
            minus3_Valid.text = tmpMn1
            minus4_Valid.text = tmpMn2
            root.hour1FE = tmpHr1; root.hour2FE = tmpHr2
            root.min1FE = tmpMn1; root.min2FE = tmpMn2
        }
    }

    function pollCarStatus() {
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState !== XMLHttpRequest.DONE) return
                try {
                    var j = JSON.parse(x.responseText)
                    if (!j) return
                    var pts = []
                    if (j.OIL_C_OK === 1 && j.OIL_C !== undefined) pts.push("Öl " + Math.round(Number(j.OIL_C)) + " °C")
                    if (j.COOL_C_OK === 1 && j.COOL_C !== undefined) pts.push("Wasser " + Math.round(Number(j.COOL_C)) + " °C")
                    if (j.BAT12_V_OK === 1 && j.BAT12_V !== undefined) pts.push(Number(j.BAT12_V).toFixed(1) + " V")
                    if (j.AMB_OK === 1 && j.AMB !== undefined) pts.push("Außen " + Number(j.AMB).toFixed(1) + " °C")
                    root.carStatusLine = pts.join("   ·   ")
                } catch (e) {}
            }
            x.open("GET", "file:///tmp/.ndg_can.json", true)
            x.send()
        } catch (e) {}
    }

    Timer {
        interval: 2500; running: root.visible; repeat: true; triggeredOnStart: true
        onTriggered: root.pollCarStatus()
    }

    Component.onCompleted: updateTime()

    // Deep OLED / Material 3 canvas
    Rectangle {
        id: idStandbyBackground
        anchors.fill: parent
        color: "#080B10"
    }

    // Subtle elevated Material You center card
    Rectangle {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 16
        width: isWideScreen ? 920 : 760
        height: 410
        radius: 36
        color: "#111620"
        border.color: "#1FFFFFFF"
        border.width: 1
    }

    MouseArea {
        anchors.fill: parent
        enabled: AppStandbyClockModel.enableTouch
        onClicked: {
            QML_Handler.qmlSendEvtKey(HMIEVENTS.KEY_EVT_STANDBYSCREEN_TOUCHED)
        }
    }

    Item {
        id: group
        width: isWideScreen ? ConstantModel.SCREEN_BOOT_WIDE_WIDTH : ConstantModel.SCREEN_WIDTH
        height: ConstantModel.SCREEN_HEIGHT

        Item {
            id: rectValidTime
            visible: AppStandbyClockModel.timeValid
            anchors.horizontalCenter: parent.horizontalCenter
            y: 285 - height / 2
            width: clockRow.width
            height: clockRow.height

            Row {
                id: clockRow
                spacing: 4
                QText { id: minus1_Valid; font.pixelSize: 132; font.bold: true; color: "#F4F7FC" }
                QText { id: minus2_Valid; font.pixelSize: 132; font.bold: true; color: "#F4F7FC" }
                QText {
                    id: img_semi_colon
                    font.pixelSize: 124; font.bold: true; color: "#64B5F6"
                    text: (AppStandbyClockModel.generalLanguage == APPENUMS.E_LANGUAGE_FN) ? "." : ":"
                }
                QText { id: minus3_Valid; font.pixelSize: 132; font.bold: true; color: "#DCE6F5" }
                QText { id: minus4_Valid; font.pixelSize: 132; font.bold: true; color: "#DCE6F5" }
                Item {
                    id: ampmValid
                    visible: AppStandbyClockModel.timeValid && AppStandbyClockModel.isTimeFormat12
                    width: visible ? textAMPM.contentWidth + 14 : 0
                    height: 120
                    QText {
                        id: textAMPM
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                        anchors.left: parent.left; anchors.leftMargin: 10
                        font.pixelSize: 30; color: "#8FA0B8"
                        text: ampmVal === APPENUMS.E_CLOCK_FORMAT_AM ? TranslationModel.STR_STANDBY_AM : (ampmVal === APPENUMS.E_CLOCK_FORMAT_PM ? TranslationModel.STR_STANDBY_PM : "")
                    }
                }
            }
        }

        Item {
            id: rectInValidTime
            visible: !AppStandbyClockModel.timeValid
            anchors.centerIn: parent
            width: invalidTxt.contentWidth; height: invalidTxt.contentHeight
            QText { id: invalidTxt; font.pixelSize: 120; color: "#5C687A"; text: "-- : --" }
        }

        QHMI_Calendar {
            id: calendar
            visible: AppStandbyClockModel.timeValid
            valid: AppStandbyClockModel.timeValid
            text_calendar_x: (AppStandbyClockModel.vehicleVariant === 5) ? ConstantModel.CALENDAR_DIGITAL_STR_POS_X : ConstantModel.CALENDAR_ANALOG_STR_POS_X_FE
            text_calendar_y: 418
            text_w: (AppStandbyClockModel.vehicleVariant === 5) ? ConstantModel.CALENDAR_DIGITAL_STR_WIDTH : ConstantModel.CALENDAR_ANALOG_STR_WIDTH_FE
            h_align_mode: (AppStandbyClockModel.vehicleVariant === 5) ? ConstantModel.CALENDAR_MODE_ALIGN_CENTER : ConstantModel.CALENDAR_MODE_ALIGN_CENTER_FE
            text_calendar_size: 32
        }

        // Live Material vehicle status pill (shown automatically when engine/CAN data is active)
        Rectangle {
            visible: root.carStatusLine !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: 486
            height: 44; radius: 22
            width: statusTxt.contentWidth + 44
            color: "#1A64B5F6"
            border.color: "#3864B5F6"
            border.width: 1

            QText {
                id: statusTxt
                anchors.centerIn: parent
                font.pixelSize: 22
                color: "#B8D4F5"
                text: root.carStatusLine
            }
        }
    }
}
EOF

  # Statusbar stays 100% stock (user preference)
}

write_late_qml() {
  mkdir -p "$D/pop" "$D/aw" "$D/mw"

  # 7. SystemPopup Material 3 Dialog Frame (QVerticalButton.qml) — styles all 45+ popups & call dialogs!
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

        // Hidden stock top image preserves fallback sourceSize.width when btnWidth is not overridden
        QThemeImage {
            id: top_image
            visible: false
            opacity: 0
            width: sourceSize.width
            height: sourceSize.height
            themeSource: topImages[0]
        }

        // Soft Material 3 elevation shadow
        Rectangle {
            x: -4; y: 6
            width: parent.width + 8
            height: parent.height + 4
            radius: 30
            color: "#66000000"
        }

        // Material 3 dark elevated dialog surface
        Rectangle {
            anchors.fill: parent
            radius: 28
            color: "#F4141923"
            border.color: "#33FFFFFF"
            border.width: 1

            // Subtle top inner highlight line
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

  # 8. SystemPopup Material 3 Action Pill Buttons (QHorizontalButton.qml)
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

        // Hidden stock image preserves fallback sourceSize.height (78 px)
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

  # 9. SystemPopup Material 3 Smooth Scale+Fade Open/Close (PopupItem.qml)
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

  # 10. AssistantWindow Right Panel Material 3 Dark Surface (Screen_AppAW4G.qml & Screen_AppAW.qml)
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
  # 11. Right-Side Next-Track / Now-Playing Slide-In Card (MediaWidget/qml_new_gui/qml_new2.0/common)
  # Replaces the square PNG-framed right-side media OSD with a sleek Material 3 rounded dark glass card,
  # rounded album art (OpacityMask radius 26), clean tonal source pill, and smooth Material pill progress bar.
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
    clip: true

    // Deep Material 3 dark base behind the rounded card
    Rectangle {
        anchors.fill: parent
        color: "#090C12"
    }

    // Elevated Material 3 frosted dark card container (with clipped blurred album art strictly inside)
    Item {
        id: cardFrame
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 8
        clip: true

        Item {
            id: item_BG
            anchors.fill: parent
            clip: true
            visible: false

            Rectangle {
                id: bg
                anchors.fill: parent
                color: "#111620"
            }

            Image {
                id: album_art
                anchors.fill: parent
                clip: true
                source: isCoverArt ? imageSource : ""
                sourceSize.width: 320
                sourceSize.height: 320
                cache: false
                opacity: isCoverArt ? 0.34 : 0.0
                fillMode: Image.PreserveAspectCrop
                visible: !isLastMediaSource && !isSoundOfNature && isCoverArt
            }
        }

        GaussianBlur {
            id: cover_art_blur
            anchors.fill: parent
            source: item_BG
            radius: 32
            samples: 20
            deviation: 12
            visible: false
        }

        Rectangle {
            id: cardMask
            anchors.fill: parent
            radius: 28
            color: "black"
            visible: false
        }

        OpacityMask {
            anchors.fill: parent
            source: (!isLastMediaSource && !isSoundOfNature && root.isCoverArt) ? cover_art_blur : item_BG
            maskSource: cardMask
        }

        Rectangle {
            anchors.fill: parent
            radius: 28
            color: "#A812161F"
            border.color: "#28FFFFFF"
            border.width: 1
        }
    }

    // Soft elevation shadow behind rounded album cover
    Rectangle {
        visible: !isLastMediaSource && !isSoundOfNature && isShowCoverArt && isCoverArt
        anchors.centerIn: coverArtBox
        anchors.verticalCenterOffset: 8
        width: 226; height: 226; radius: 28
        color: "#77000000"
    }

    // Rounded Material 3 album artwork (strictly clipped to 228x228 even for 16:9 thumbnails)
    Item {
        id: coverArtBox
        width: 228; height: 228
        clip: true
        anchors {
            top: parent.top
            topMargin: {
                if ((MediaWidgetModelAW.disableFeature || MediaWidgetModelAW.isPhoneProjectionIsRunning || isLastMediaSource)) {
                    if (isIncommingCall) return fullSize ? 168 : 124
                    return fullSize ? 216 : 172
                }
                if (MediaWidgetModelAW.isAVOFF) return fullSize ? 212 : 148
                if (!MediaWidgetModelAW.isSSOSD && !MediaWidgetModelAW.disableFeature) return fullSize ? 168 : 124
                return fullSize ? 206 : 144
            }
            horizontalCenter: parent.horizontalCenter
        }
        visible: !isLastMediaSource && !isSoundOfNature && isShowCoverArt

        Item {
            id: coverArtClip
            anchors.fill: parent
            clip: true
            visible: !isCoverArt

            Image {
                id: cover_art
                anchors.fill: parent
                clip: true
                source: isLastMediaSource ? ("image://" + ImageProviderID + RESOURCE.split_bg_me_acc + dayNightSuffixAW) : imageSource
                sourceSize.width: 256
                sourceSize.height: 256
                fillMode: isCoverArt ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                cache: false
                smooth: true
            }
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
            source: coverArtClip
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

    // Material 3 Tonal Source Pill Chip at top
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

  # Patch QHMI_PlayingInfoSP.qml cleanly in RAM: remove Text.Outline halo for crisp Material 3 typography
  if [ -f "$MW_BASE/QHMI_PlayingInfoSP.qml" ] && ! is_mnt "$MW_BASE/QHMI_PlayingInfoSP.qml"; then
    sed -e 's/text\.style:[[:space:]]*!isAdvanceMode ? Text\.Outline : Text\.Normal/text.style: Text.Normal/g' \
        -e 's/CONST\.GENERAL_COLOR_ALBUM_INFO/"#9AA8BC"/g' \
        "$MW_BASE/QHMI_PlayingInfoSP.qml" > "$D/mw/QHMI_PlayingInfoSP.qml"
  fi
}

do_early() {
  # One-shot per boot/enable: NEVER truncate live bind-mounted sbc/*.qml files while AppStandbyClock may be reading them!
  mkdir /tmp/.ndg_mat_early.lock 2>/dev/null || return 0
  write_early_qml
  # Always ensure legacy Statusbar mounts are removed (keep Top Bar 100% stock)
  for _stf in main.qml QButton.qml QMenuButton.qml; do
    unbind_one "$STT_BASE/$_stf"
  done
  if [ -d "$SBC_BASE" ]; then
    bind_one "$D/sbc/QHMI_ToggleButton.qml" "$SBC_BASE/components/QHMI_ToggleButton.qml"
    bind_one "$D/sbc/QHMI_ProfileImage.qml" "$SBC_BASE/components/QHMI_ProfileImage.qml"
    bind_one "$D/sbc/Screen_AppStandbyClock_Confirm_Profile.qml" "$SBC_BASE/Screen_AppStandbyClock_Confirm_Profile.qml"
    bind_one "$D/sbc/Screen_AppStandbyClock_Confirm.qml" "$SBC_BASE/Screen_AppStandbyClock_Confirm.qml"
    bind_one "$D/sbc/Screen_AppStandbyClock_Digital.qml" "$SBC_BASE/Screen_AppStandbyClock_Digital.qml"
  fi
}

do_on() {
  do_early
  write_late_qml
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
  echo "material-ui: ON (Material 3 Welcome Greeting, Standby Clock, System Popups & Right-Side Next-Track Card; Top Bar stock)" >>"$L"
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
  for _stf in main.qml QButton.qml QMenuButton.qml; do
    unbind_one "$STT_BASE/$_stf"
  done
  for _sbf in components/QHMI_ToggleButton.qml components/QHMI_ProfileImage.qml Screen_AppStandbyClock_Digital.qml Screen_AppStandbyClock_Confirm_Profile.qml Screen_AppStandbyClock_Confirm.qml; do
    unbind_one "$SBC_BASE/$_sbf"
  done
  rm -rf /tmp/.ndg_mat_early.lock
  if [ "$_pop_changed" = 1 ]; then
    reload_app NotificationManager
  fi
  if [ "$_aw_changed" = 1 ]; then
    reload_app AppAssistantWindow
  fi
  echo "material-ui: OFF (stock System Popups, Standby Clock, Welcome Screen & Right-Side Media Card restored)" >>"$L"
}

case "${1:-apply}" in
  early) do_early ;;
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^MATERIAL_UI=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
