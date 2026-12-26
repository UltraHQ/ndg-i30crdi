// Diagnose · Fehlerspeicher (UDS / OBD-II over C-CAN can1)
// Reads and optionally clears DTCs across Hyundai i30 PD ECUs (0x7E0 ECM, 0x7E1 7-DCT, 0x7D1 ABS/ESP, 0x7D4 MDPS, etc.).
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    property var res: null
    property bool busy: false
    property bool clearArm: false
    property string ecuFilter: ""
    property real spd: (hub && hub.f && hub.f.spd !== undefined && !isNaN(hub.f.spd)) ? Number(hub.f.spd) : 0

    function loadRes() {
        if (!hub) return
        hub.readTo("/tmp/.ndg_diag.json", function(t) {
            if (!t || t === "") return
            try {
                var j = JSON.parse(t)
                pg.res = j
                pg.busy = false
            } catch (e) {}
        })
    }

    function runScan() {
        if (!hub || pg.busy) return
        pg.clearArm = false
        pg.busy = true
        hub.tap("diag.scan")
        pollT.tries = 0
        pollT.start()
    }

    function runClear() {
        if (!hub || pg.busy) return
        if (pg.spd > 1.5) {
            hub.tapMsg = "Löschen nur im Stand erlaubt!"
            pg.clearArm = false
            return
        }
        if (!pg.clearArm) {
            pg.clearArm = true
            armT.restart()
            return
        }
        pg.clearArm = false
        armT.stop()
        pg.busy = true
        hub.tap("diag.clear")
        pollT.tries = 0
        pollT.start()
    }

    function filteredDtcs() {
        if (!pg.res || !pg.res.dtcs) return []
        if (pg.ecuFilter === "") return pg.res.dtcs
        var out = []
        for (var i = 0; i < pg.res.dtcs.length; i++) {
            if (pg.res.dtcs[i].tx === pg.ecuFilter) out.push(pg.res.dtcs[i])
        }
        return out
    }

    Timer { id: armT; interval: 6000; repeat: false; onTriggered: pg.clearArm = false }
    Timer {
        id: pollT; interval: 800; repeat: true
        property int tries: 0
        onTriggered: {
            tries++
            pg.loadRes()
            if (!pg.busy || tries >= 14) { pg.busy = false; stop() }
        }
    }
    Component.onCompleted: pg.loadRes()

    // Header
    Text { id: ttl; x: 0; y: 0; text: "Diagnose · Fehlerspeicher"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 32 }
    Text {
        x: ttl.width + 18; y: 10; width: pg.width - ttl.width - 260; elide: Text.ElideRight
        color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
        text: pg.busy ? "Scanne Steuergeräte über C-CAN (can1)…"
              : (!pg.res ? "UDS / OBD-II über C-CAN (can1) · Zündung EIN"
                 : (pg.res.ok ? (pg.res.online + "/" + pg.res.total_ecus + " Steuergeräte · Stand " + pg.res.time)
                              : (pg.res.error || "Fehler beim Scannen")))
    }

    // Status pill
    Rectangle {
        anchors.right: parent.right; y: 2; width: 224; height: 38; radius: 19
        color: "#16181D"
        border.width: 2
        border.color: pg.busy ? "#4B8BF0"
                      : (!pg.res ? "#43464D"
                         : (!pg.res.ok ? "#F06A5B"
                            : (pg.res.dtc_count === 0 ? "#5BD17A" : "#F06A5B")))
        Text {
            anchors.centerIn: parent; font.family: "HKMC_FONT_B"; font.pixelSize: 16
            color: parent.border.color
            text: pg.busy ? "SCAN LÄUFT…"
                  : (!pg.res ? "BEREIT"
                     : (!pg.res.ok ? "KEIN ZUGRIFF"
                        : (pg.res.dtc_count === 0 ? "0 FEHLER · OK" : (pg.res.dtc_count + " FEHLER GEFUNDEN"))))
        }
    }

    // Action bar
    Row {
        id: actRow; x: 0; y: 48; spacing: 12
        Rectangle {
            width: 250; height: 50; radius: 12
            color: pg.busy ? "#1D2430" : (scMa.pressed ? "#2B5E38" : "#1F4428")
            border.color: pg.busy ? "#4B8BF0" : "#5BD17A"; border.width: 2
            Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
                   text: pg.busy ? "Scanne…" : "Fehlerspeicher scannen" }
            MouseArea { id: scMa; anchors.fill: parent; enabled: !pg.busy; onClicked: pg.runScan() }
        }
        Rectangle {
            width: 290; height: 50; radius: 12
            opacity: (pg.busy || pg.spd > 1.5) ? 0.45 : 1.0
            color: pg.clearArm ? (clMa.pressed ? "#8A2B24" : "#6E231D") : (clMa.pressed ? "#3A2222" : "#251A1A")
            border.color: pg.clearArm ? "#FF7A6B" : "#B0503F"; border.width: 2
            Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 19
                   text: pg.spd > 1.5 ? "Löschen (nur im Stand)"
                         : (pg.clearArm ? "Nochmal tippen: Löschen!" : "Alle Fehler löschen") }
            MouseArea { id: clMa; anchors.fill: parent; enabled: !pg.busy; onClicked: pg.runClear() }
        }
        Rectangle {
            width: 240; height: 50; radius: 12
            color: huMa.pressed ? "#2B2F38" : "#1B1E24"
            border.color: "#43464D"; border.width: 1
            Text { anchors.centerIn: parent; color: "#D7DADD"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                   text: "HU-Diagnose (EngMode)" }
            MouseArea { id: huMa; anchors.fill: parent; onClicked: if (pg.hub) pg.hub.tap("core.eng-full") }
        }
    }

    // ECU grid chips (2 rows x 5)
    Grid {
        id: ecuGrid; x: 0; y: 110; width: pg.width; columns: 5; spacing: 8
        Repeater {
            model: (pg.res && pg.res.ecus) ? pg.res.ecus : []
            delegate: Rectangle {
                width: Math.floor((ecuGrid.width - 32) / 5); height: 52; radius: 10
                property bool sel: pg.ecuFilter === modelData.tx
                color: sel ? "#222E3D" : (modelData.ok ? (modelData.dtcs > 0 ? "#2D1A1A" : "#15231B") : "#15161A")
                border.width: sel ? 2 : 1
                border.color: sel ? "#6AB4F0" : (modelData.ok ? (modelData.dtcs > 0 ? "#F06A5B" : "#386B46") : "#2A2D34")
                Text { x: 10; y: 6; width: parent.width - 76; elide: Text.ElideRight; color: modelData.ok ? "#F4F5F6" : "#6B7077"
                       font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: modelData.short }
                Text { x: 10; y: 28; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: modelData.tx }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    font.family: "HKMC_FONT_B"; font.pixelSize: 15
                    color: !modelData.ok ? "#5C6168" : (modelData.dtcs > 0 ? "#F06A5B" : "#5BD17A")
                    text: !modelData.ok ? "—" : (modelData.dtcs > 0 ? (modelData.dtcs + " DTC") : "OK")
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: pg.ecuFilter = (pg.ecuFilter === modelData.tx) ? "" : modelData.tx
                }
            }
        }
    }

    // DTC list container
    Rectangle {
        x: 0; y: (pg.res && pg.res.ecus && pg.res.ecus.length > 0) ? 232 : 114
        width: pg.width; height: pg.height - y - 28; radius: 14
        color: "#131519"; border.color: "#262930"; border.width: 1

        Text {
            visible: pg.filteredDtcs().length === 0
            anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            color: (!pg.res || !pg.res.ok) ? "#8A8F96" : "#5BD17A"
            font.family: "HKMC_FONT_R"; font.pixelSize: 22
            text: pg.busy ? "Frage alle Steuergeräte ab…"
                  : (!pg.res ? "Tippe auf „Fehlerspeicher scannen“, um Motor, 7-DCT, ABS/ESP, Lenkung, Tacho, Airbag, Klima & BCM auszulesen."
                     : (!pg.res.ok ? (pg.res.error || "Scan fehlgeschlagen (Zündung eingeschaltet?)")
                        : (pg.ecuFilter !== "" ? "Keine Fehlercodes in diesem Steuergerät."
                           : "Keine Fehlercodes im Fahrzeug gespeichert.")))
        }

        Flickable {
            id: dtcFl; anchors.fill: parent; anchors.margins: 12; clip: true
            contentWidth: width; contentHeight: dtcCol.height
            interactive: contentHeight > height
            flickableDirection: Flickable.VerticalFlick; boundsBehavior: Flickable.StopAtBounds

            Column {
                id: dtcCol; width: parent.width; spacing: 8
                Repeater {
                    model: pg.filteredDtcs()
                    delegate: Rectangle {
                        width: dtcCol.width; height: 68; radius: 10
                        color: "#1B1D23"; border.color: modelData.active ? "#F06A5B" : "#3A3E47"; border.width: 1

                        Rectangle {
                            x: 12; y: 14; width: 132; height: 40; radius: 8
                            color: modelData.active ? "#3D1D1A" : "#252932"
                            border.color: modelData.active ? "#F06A5B" : "#5C6168"; border.width: 1
                            Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 20; text: modelData.code }
                        }
                        Text {
                            x: 158; y: 10; width: parent.width - 420; elide: Text.ElideRight
                            color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
                            text: modelData.desc
                        }
                        Text {
                            x: 158; y: 38; width: parent.width - 420; elide: Text.ElideRight
                            color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
                            text: modelData.ecu_full + " (" + modelData.tx + ") · Status 0x" + ("0" + Number(modelData.status).toString(16).toUpperCase()).slice(-2)
                        }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            Rectangle {
                                visible: modelData.mil === 1; width: 54; height: 28; radius: 14; color: "#4A1C19"; border.color: "#F06A5B"; border.width: 1
                                Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "MIL" }
                            }
                            Rectangle {
                                visible: modelData.active === 1; width: 72; height: 28; radius: 14; color: "#4A221A"; border.color: "#F06A5B"; border.width: 1
                                Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "AKTIV" }
                            }
                            Rectangle {
                                visible: modelData.confirmed === 1 && modelData.active !== 1; width: 96; height: 28; radius: 14; color: "#3A2F16"; border.color: "#D9A441"; border.width: 1
                                Text { anchors.centerIn: parent; color: "#D9A441"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "GESPEICHERT" }
                            }
                            Rectangle {
                                visible: modelData.pending === 1 && modelData.active !== 1 && modelData.confirmed !== 1; width: 86; height: 28; radius: 14; color: "#1E2B3A"; border.color: "#6AB4F0"; border.width: 1
                                Text { anchors.centerIn: parent; color: "#6AB4F0"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "PENDING" }
                            }
                        }
                    }
                }
            }
        }
    }

    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
