// Factory N-Mode Unlock page (RAM-only). Sets HighPerformanceCar (byte 0x21 bit 3) in MICOM_STATUS_MESSAGE SysV shared
// memory and reloads AppHomeScreen so the built-in 212-file ICE N-Mode UI (gauges, G-force, lap/0-100 timer) loads.
// Also provides direct one-tap shortcuts into AppHomeScreen's factory N-Mode screens via QML_Handler.qmlChangeTopMsg.
import QtQuick 2.3

NdgActionPage {
    id: pg
    property var nm: ({})
    property bool shmFound: nm && nm.found === 1
    property bool shmUnlocked: nm && nm.unlocked === 1
    property bool hmiActive: {
        try {
            if (typeof AppHomeModel !== "undefined" && AppHomeModel && AppHomeModel.nModeFlag !== undefined)
                return !!AppHomeModel.nModeFlag
        } catch (e) {}
        return shmUnlocked
    }
    property bool hasHandler: typeof QML_Handler !== "undefined" && typeof HMIEVENTS !== "undefined"

    function pollShm() {
        pg.readTo("/tmp/.ndg_nmode.json", function(t) {
            if (!t) return
            try { var j = JSON.parse(t); if (j) pg.nm = j } catch (e) {}
        })
    }
    Timer { interval: 1500; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.pollShm() }

    function openFactoryScreen(evName) {
        if (!pg.hasHandler) {
            if (pg.hub) pg.hub.tapMsg = "QML_Handler unavailable outside AppHomeScreen"
            return
        }
        try {
            var ev = HMIEVENTS[evName]
            if (ev === undefined) {
                if (pg.hub) pg.hub.tapMsg = "event " + evName + " not in HMIEVENTS"
                return
            }
            if (pg.hub) pg.hub.closeRequested()
            QML_Handler.qmlChangeTopMsg(ev)
        } catch (e) {
            if (pg.hub) pg.hub.tapMsg = "open failed: " + e
        }
    }

    Flickable {
        id: fl; x: 0; y: 0; width: pg.width; height: pg.height - 26
        contentWidth: pg.width; contentHeight: col.y + col.height + 16; clip: true
        flickableDirection: Flickable.VerticalFlick; boundsBehavior: Flickable.StopAtBounds

        Text { id: ttl; x: 0; y: 0; text: "N Mode Unlock"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 34 }
        Text { id: subT; x: ttl.width + 18; y: 12; text: "factory ICE N-performance UI · RAM-only (reboot without stick = stock)"
               color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 20 }
        Text { x: subT.x + subT.width + 20; y: 14; width: pg.cw - x; elide: Text.ElideRight
               color: "#9FE0A0"; font.family: "HKMC_FONT_R"; font.pixelSize: 17; text: pg.hub ? pg.hub.tapMsg : "" }

        Column {
            id: col; x: 0; y: 52; width: pg.cw; spacing: 12

            NdgCard {
                width: pg.cw; height: 326; title: "Factory N Mode status (RAM-only)"
                note: pg.shmFound ? ("shm id " + pg.nm.shmid + " · byte 0x21 = " + pg.nm.byte21) : "MICOM_STATUS_MESSAGE"

                Row {
                    x: 0; y: 4; spacing: 14
                    Rectangle {
                        width: 210; height: 48; radius: 24
                        color: pg.hmiActive ? "#173620" : (pg.shmUnlocked ? "#332B14" : "#22242A")
                        border.color: pg.hmiActive ? "#5BD17A" : (pg.shmUnlocked ? "#D9A441" : "#3E424A"); border.width: 2
                        Text {
                            anchors.centerIn: parent; font.family: "HKMC_FONT_B"; font.pixelSize: 21
                            color: pg.hmiActive ? "#7CF08A" : (pg.shmUnlocked ? "#F0D08A" : "#B4B9BF")
                            text: pg.hmiActive ? "UNLOCKED · LIVE" : (pg.shmUnlocked ? "SHM SET · RELOAD" : "LOCKED (STOCK)")
                        }
                    }
                    NdgActionPill { width: 190; text: "Unlock N Mode"; f: "n-mode.unlock"; pgRef: pg }
                    NdgActionPill { width: 180; text: "Restore stock"; f: "n-mode.restore"; pgRef: pg }
                }

                Text {
                    x: 0; y: 62; width: parent.width - 24; wrapMode: Text.WordWrap
                    color: "#B4B9BF"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                    text: "Unlocks Hyundai's built-in 212-screen N-Mode UI in AppHomeScreen (NEW GUI) by setting HighPerformanceCar in RAM shared memory and reloading the home screen (~6 s blink). No file on /app or /rw_data is altered."
                }

                Item {
                    x: 0; y: 122; width: parent.width - 24; height: 48
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 0; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 21
                           text: "Unlock automatically at USB plug / boot" }
                    NdgToggle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        on: pg.setting("NMODE_AUTO", 0) === 1
                        busy: pg.pending === "NMODE_AUTO"
                        onToggled: pg.pick("NMODE_AUTO", pg.setting("NMODE_AUTO", 0) === 1 ? 0 : 1)
                    }
                }

                Item {
                    x: 0; y: 174; width: parent.width - 24; height: 48
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 0; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 21
                           text: "2024 Facelift Track / Racing UI (nModeTrackUI)" }
                    NdgToggle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        on: pg.setting("NMODE_TRACK_UI", 0) === 1
                        busy: pg.pending === "NMODE_TRACK_UI"
                        onToggled: {
                            var nv = pg.setting("NMODE_TRACK_UI", 0) === 1 ? 0 : 1
                            try { if (typeof AppNModeModel !== "undefined" && AppNModeModel) AppNModeModel.nModeTrackUI = (nv === 1) } catch (e) {}
                            pg.pick("NMODE_TRACK_UI", nv)
                        }
                    }
                }

                Item {
                    x: 0; y: 226; width: parent.width - 24; height: 48
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 0; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 21
                           text: "Feed live 1.6 CRDi C-CAN data into Factory N Mode" }
                    NdgToggle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        on: pg.setting("NMODE_CRDI_FEED", 1) === 1
                        busy: pg.pending === "NMODE_CRDI_FEED"
                        onToggled: pg.pick("NMODE_CRDI_FEED", pg.setting("NMODE_CRDI_FEED", 1) === 1 ? 0 : 1)
                    }
                }
            }

            NdgCard {
                width: pg.cw; height: 194; title: "Open factory N Mode screens"
                note: pg.hmiActive ? "ready — tap any screen to jump straight in" : "unlock N Mode above first"

                Text {
                    x: 0; y: 0; width: parent.width - 24; wrapMode: Text.WordWrap
                    color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                    text: "Once unlocked, N Mode appears in All Menus and home-screen widgets. You can also jump directly into each factory N screen from here:"
                }

                Row {
                    x: 0; y: 58; spacing: 12
                    Repeater {
                        model: [
                            { t: "N Mode Main ▶", e: "EVT_GOTO_N_MODE", w: 220 },
                            { t: "N Gauges (Oil/Boost) ▶", e: "EVT_GOTO_N_MODE_GAUGES", w: 270 },
                            { t: "G-Force Meter ▶", e: "EVT_GOTO_N_MODE_GFORCE", w: 220 },
                            { t: "Lap & 0-100 Timer ▶", e: "EVT_GOTO_N_MODE_PERFORMMANCE_TIMER", w: 250 }
                        ]
                        Rectangle {
                            width: modelData.w; height: 52; radius: 26
                            opacity: pg.hmiActive ? 1.0 : 0.45
                            color: scMa.pressed ? "#23472C" : "#162C1C"
                            border.color: pg.hmiActive ? "#5BD17A" : "#3E424A"; border.width: 2
                            Text { anchors.centerIn: parent; color: "#E6F4E8"; font.family: "HKMC_FONT_B"; font.pixelSize: 20; text: modelData.t }
                            MouseArea { id: scMa; anchors.fill: parent; onClicked: if (pg.hmiActive) pg.openFactoryScreen(modelData.e) }
                        }
                    }
                }
            }

            NdgCard {
                width: pg.cw; height: 158; title: "1.6 CRDi live bridge & 2024 Track UI"
                Column {
                    x: 0; y: 0; width: parent.width - 24; spacing: 6
                    Text { width: parent.width; wrapMode: Text.WordWrap; color: "#D7DADD"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                           text: "• Live CRDi Bridge: feeds real C-CAN turbo boost, PS, Nm, oil temp, coolant, throttle, brake pressure, RPM & 7-DCT gear directly into Hyundai's original N-Mode gauges & graphs." }
                    Text { width: parent.width; wrapMode: Text.WordWrap; color: "#D7DADD"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                           text: "• 2024 Facelift Track / Racing UI: switches AppNModeModel.nModeTrackUI live between the 2021 i30 N layout and the newer 2024 Racing/Track dual-gauges & widgets." }
                }
            }
        }
    }
    NdgScrollHint { flick: fl }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
