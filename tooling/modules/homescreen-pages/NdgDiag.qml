// Diagnose · Fehlerspeicher & Live-Sensoren (UDS / OBD-II over C-CAN can1)
// Tab 0: DTC scanner & standstill-gated clearer across 10 Hyundai i30 PD ECUs.
// Tab 1: Euro-6d OBD-II & UDS live sensors (DPF diff pressure, DPF/EGT temps, regen trigger %, AdBlue, MAF, 48V BMS).
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    property int tab: 0          // 0 = Fehlerspeicher, 1 = Live-Sensoren
    property var res: null
    property var live: null
    property bool busy: false
    property bool liveBusy: false
    property bool autoLive: false
    property bool clearArm: false
    property string ecuFilter: ""
    property string probeMsg: ""
    property real spd: (hub && hub.f && hub.f.spd !== undefined && !isNaN(hub.f.spd)) ? Number(hub.f.spd) : 0

    function f1(v, d) { return (v === undefined || v === null || isNaN(Number(v))) ? "--" : Number(v).toFixed(d === undefined ? 1 : d) }

    function loadRes() {
        if (!hub) return
        hub.readTo("/tmp/.ndg_diag.json", function(t) {
            if (!t || t === "") return
            try { pg.res = JSON.parse(t); pg.busy = false } catch (e) {}
        })
    }

    function loadLive() {
        if (!hub) return
        hub.readTo("/tmp/.ndg_diag_live.json", function(t) {
            if (!t || t === "") return
            try { pg.live = JSON.parse(t); pg.liveBusy = false } catch (e) {}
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

    function runLive() {
        if (!hub || pg.liveBusy) return
        pg.liveBusy = true
        hub.tap("diag.live")
        livePollT.tries = 0
        livePollT.start()
    }

    function runProbe() {
        if (!hub) return
        pg.probeMsg = "Exportiere uds_probe.txt auf USB…"
        hub.tap("diag.probe")
        probeDoneT.restart()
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
    Timer { id: probeDoneT; interval: 3500; repeat: false; onTriggered: pg.probeMsg = "Gespeichert: USB/uds_probe.txt" }
    Timer {
        id: pollT; interval: 800; repeat: true
        property int tries: 0
        onTriggered: {
            tries++
            pg.loadRes()
            if (!pg.busy || tries >= 14) { pg.busy = false; stop() }
        }
    }
    Timer {
        id: livePollT; interval: 600; repeat: true
        property int tries: 0
        onTriggered: {
            tries++
            pg.loadLive()
            if (!pg.liveBusy || tries >= 10) { pg.liveBusy = false; stop() }
        }
    }
    Timer {
        id: autoLiveT; interval: 3000; repeat: true
        running: pg.visible && pg.tab === 1 && pg.autoLive
        onTriggered: pg.runLive()
    }
    Component.onCompleted: { pg.loadRes(); pg.loadLive() }

    // Header + Tab switcher
    Text { id: ttl; x: 0; y: 0; text: "Diagnose"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 32 }

    Row {
        x: ttl.width + 20; y: 2; spacing: 10
        Repeater {
            model: [ { i: 0, l: "Fehlerspeicher (DTC)" }, { i: 1, l: "Live-Werte (DPF · EGT · 48V)" } ]
            delegate: Rectangle {
                width: modelData.i === 0 ? 235 : 300; height: 40; radius: 20
                color: pg.tab === modelData.i ? "#1F3626" : "#181A20"
                border.color: pg.tab === modelData.i ? "#5BD17A" : "#343842"; border.width: pg.tab === modelData.i ? 2 : 1
                Text { anchors.centerIn: parent; color: pg.tab === modelData.i ? "#FFFFFF" : "#A3A8AE"
                       font.family: pg.tab === modelData.i ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 17; text: modelData.l }
                MouseArea { anchors.fill: parent; onClicked: { pg.tab = modelData.i; if (modelData.i === 1 && !pg.live) pg.runLive() } }
            }
        }
    }

    // Status pill (right)
    Rectangle {
        anchors.right: parent.right; y: 2; width: 224; height: 40; radius: 20
        color: "#16181D"; border.width: 2
        border.color: pg.tab === 0
                      ? (pg.busy ? "#4B8BF0" : (!pg.res ? "#43464D" : (!pg.res.ok ? "#F06A5B" : (pg.res.dtc_count === 0 ? "#5BD17A" : "#F06A5B"))))
                      : (pg.liveBusy ? "#4B8BF0" : (!pg.live ? "#43464D" : (pg.live.ok ? "#5BD17A" : "#F06A5B")))
        Text {
            anchors.centerIn: parent; font.family: "HKMC_FONT_B"; font.pixelSize: 15
            color: parent.border.color
            text: pg.tab === 0
                  ? (pg.busy ? "SCAN LÄUFT…" : (!pg.res ? "BEREIT" : (!pg.res.ok ? "KEIN ZUGRIFF" : (pg.res.dtc_count === 0 ? "0 FEHLER · OK" : (pg.res.dtc_count + " FEHLER")))))
                  : (pg.liveBusy ? "LESE UDS…" : (!pg.live ? "BEREIT" : (pg.live.ok ? ("LIVE · " + pg.live.time) : "KEINE ANTWORT")))
        }
    }

    // ==================== TAB 0: FEHLERSPEICHER (DTC) ====================
    Item {
        visible: pg.tab === 0
        x: 0; y: 52; width: pg.width; height: pg.height - 78

        Row {
            id: actRow; x: 0; y: 0; spacing: 12
            Rectangle {
                width: 250; height: 48; radius: 12
                color: pg.busy ? "#1D2430" : (scMa.pressed ? "#2B5E38" : "#1F4428")
                border.color: pg.busy ? "#4B8BF0" : "#5BD17A"; border.width: 2
                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 19
                       text: pg.busy ? "Scanne…" : "Fehlerspeicher scannen" }
                MouseArea { id: scMa; anchors.fill: parent; enabled: !pg.busy; onClicked: pg.runScan() }
            }
            Rectangle {
                width: 286; height: 48; radius: 12
                opacity: (pg.busy || pg.spd > 1.5) ? 0.45 : 1.0
                color: pg.clearArm ? (clMa.pressed ? "#8A2B24" : "#6E231D") : (clMa.pressed ? "#3A2222" : "#251A1A")
                border.color: pg.clearArm ? "#FF7A6B" : "#B0503F"; border.width: 2
                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 18
                       text: pg.spd > 1.5 ? "Löschen (nur im Stand)"
                             : (pg.clearArm ? "Nochmal tippen: Löschen!" : "Alle Fehler löschen") }
                MouseArea { id: clMa; anchors.fill: parent; enabled: !pg.busy; onClicked: pg.runClear() }
            }
            Rectangle {
                width: 235; height: 48; radius: 12
                color: huMa.pressed ? "#2B2F38" : "#1B1E24"
                border.color: "#43464D"; border.width: 1
                Text { anchors.centerIn: parent; color: "#D7DADD"; font.family: "HKMC_FONT_R"; font.pixelSize: 17
                       text: "HU-Diagnose (EngMode)" }
                MouseArea { id: huMa; anchors.fill: parent; onClicked: if (pg.hub) pg.hub.tap("core.eng-full") }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
                text: pg.res && pg.res.ok ? (pg.res.online + "/" + pg.res.total_ecus + " ECUs · " + pg.res.time) : ""
            }
        }

        Grid {
            id: ecuGrid; x: 0; y: 58; width: parent.width; columns: 5; spacing: 8
            Repeater {
                model: (pg.res && pg.res.ecus) ? pg.res.ecus : []
                delegate: Rectangle {
                    width: Math.floor((ecuGrid.width - 32) / 5); height: 50; radius: 10
                    property bool sel: pg.ecuFilter === modelData.tx
                    color: sel ? "#222E3D" : (modelData.ok ? (modelData.dtcs > 0 ? "#2D1A1A" : "#15231B") : "#15161A")
                    border.width: sel ? 2 : 1
                    border.color: sel ? "#6AB4F0" : (modelData.ok ? (modelData.dtcs > 0 ? "#F06A5B" : "#386B46") : "#2A2D34")
                    Text { x: 10; y: 5; width: parent.width - 74; elide: Text.ElideRight; color: modelData.ok ? "#F4F5F6" : "#6B7077"
                           font.family: "HKMC_FONT_B"; font.pixelSize: 15; text: modelData.short }
                    Text { x: 10; y: 26; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: modelData.tx }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        font.family: "HKMC_FONT_B"; font.pixelSize: 14
                        color: !modelData.ok ? "#5C6168" : (modelData.dtcs > 0 ? "#F06A5B" : "#5BD17A")
                        text: !modelData.ok ? "—" : (modelData.dtcs > 0 ? (modelData.dtcs + " DTC") : "OK")
                    }
                    MouseArea { anchors.fill: parent; onClicked: pg.ecuFilter = (pg.ecuFilter === modelData.tx) ? "" : modelData.tx }
                }
            }
        }

        Rectangle {
            x: 0; y: (pg.res && pg.res.ecus && pg.res.ecus.length > 0) ? 174 : 60
            width: parent.width; height: parent.height - y; radius: 14
            color: "#131519"; border.color: "#262930"; border.width: 1

            Text {
                visible: pg.filteredDtcs().length === 0
                anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                color: (!pg.res || !pg.res.ok) ? "#8A8F96" : "#5BD17A"
                font.family: "HKMC_FONT_R"; font.pixelSize: 21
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
                            width: dtcCol.width; height: 66; radius: 10
                            color: "#1B1D23"; border.color: modelData.active ? "#F06A5B" : "#3A3E47"; border.width: 1

                            Rectangle {
                                x: 12; y: 13; width: 132; height: 40; radius: 8
                                color: modelData.active ? "#3D1D1A" : "#252932"
                                border.color: modelData.active ? "#F06A5B" : "#5C6168"; border.width: 1
                                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 20; text: modelData.code }
                            }
                            Text {
                                x: 158; y: 9; width: parent.width - 420; elide: Text.ElideRight
                                color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 19; text: modelData.desc
                            }
                            Text {
                                x: 158; y: 36; width: parent.width - 420; elide: Text.ElideRight
                                color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
                                text: modelData.ecu_full + " (" + modelData.tx + ") · Status 0x" + ("0" + Number(modelData.status).toString(16).toUpperCase()).slice(-2)
                            }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Rectangle { visible: modelData.mil === 1; width: 54; height: 28; radius: 14; color: "#4A1C19"; border.color: "#F06A5B"; border.width: 1
                                    Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "MIL" } }
                                Rectangle { visible: modelData.active === 1; width: 72; height: 28; radius: 14; color: "#4A221A"; border.color: "#F06A5B"; border.width: 1
                                    Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "AKTIV" } }
                                Rectangle { visible: modelData.confirmed === 1 && modelData.active !== 1; width: 96; height: 28; radius: 14; color: "#3A2F16"; border.color: "#D9A441"; border.width: 1
                                    Text { anchors.centerIn: parent; color: "#D9A441"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "GESPEICHERT" } }
                                Rectangle { visible: modelData.pending === 1 && modelData.active !== 1 && modelData.confirmed !== 1; width: 86; height: 28; radius: 14; color: "#1E2B3A"; border.color: "#6AB4F0"; border.width: 1
                                    Text { anchors.centerIn: parent; color: "#6AB4F0"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "PENDING" } }
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== TAB 1: LIVE-WERTE (DPF · EGT · 48V) ====================
    Item {
        visible: pg.tab === 1
        x: 0; y: 52; width: pg.width; height: pg.height - 78

        Row {
            id: liveAct; x: 0; y: 0; spacing: 12
            Rectangle {
                width: 230; height: 48; radius: 12
                color: pg.liveBusy ? "#1D2430" : (lvMa.pressed ? "#2B5E38" : "#1F4428")
                border.color: pg.liveBusy ? "#4B8BF0" : "#5BD17A"; border.width: 2
                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 19
                       text: pg.liveBusy ? "Lese UDS…" : "Live-Werte abrufen" }
                MouseArea { id: lvMa; anchors.fill: parent; enabled: !pg.liveBusy; onClicked: pg.runLive() }
            }
            Rectangle {
                width: 195; height: 48; radius: 12
                color: pg.autoLive ? "#1F3626" : "#1B1E24"
                border.color: pg.autoLive ? "#5BD17A" : "#43464D"; border.width: pg.autoLive ? 2 : 1
                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 17
                       text: pg.autoLive ? "Auto 3s: AN" : "Auto 3s: AUS" }
                MouseArea { anchors.fill: parent; onClicked: { pg.autoLive = !pg.autoLive; if (pg.autoLive) pg.runLive() } }
            }
            Rectangle {
                width: 240; height: 48; radius: 12
                color: prMa.pressed ? "#2A3240" : "#1B1E24"
                border.color: "#4B8BF0"; border.width: 1
                Text { anchors.centerIn: parent; color: "#D7DADD"; font.family: "HKMC_FONT_R"; font.pixelSize: 17
                       text: "UDS-Dump auf USB" }
                MouseArea { id: prMa; anchors.fill: parent; onClicked: pg.runProbe() }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: "#9FE0A0"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
                text: pg.probeMsg
            }
        }

        property real halfW: Math.floor((width - 14) / 2)

        // Left card: DPF & Exhaust (Euro-6d OBD-II 0x7E0)
        NdgCard {
            x: 0; y: 60; width: parent.halfW; height: parent.height - 60
            title: "DPF · Abgas · AGR (ECM 0x7E0)"
            note: (pg.live && pg.live.ecm_ok) ? "MICOM VCRM · OBD-II Mode 01" : "Zündung EIN / Motor AN"
            accent: pg.live && pg.live.regen_act === 1

            Column {
                x: 0; y: 0; width: parent.width; spacing: 8
                NdgRow {
                    label: "DPF Regen-Trigger / Beladung"
                    value: (pg.live && pg.live.regen_trig !== undefined) ? (pg.f1(pg.live.regen_trig, 1) + " %") : "--"
                    valueColor: (pg.live && pg.live.regen_trig >= 80) ? "#F06A5B" : "#F0F1F2"
                    src: "PID 0x8B"
                }
                NdgBarMeter {
                    width: parent.width
                    value: (pg.live && pg.live.regen_trig !== undefined) ? pg.live.regen_trig : 0
                    max: 100; target: 85
                    fill: (pg.live && pg.live.regen_trig >= 80) ? "#F06A5B" : ((pg.live && pg.live.regen_trig >= 55) ? "#D9A441" : "#5BD17A")
                }
                NdgRow {
                    label: "DPF Regeneration"
                    value: (pg.live && pg.live.regen_act !== undefined)
                           ? (pg.live.regen_act === 1 ? "AKTIV (läuft)" : "Inaktiv")
                             + (pg.live.regen_avg_km !== undefined ? (" · Ø " + Math.round(pg.live.regen_avg_km) + " km") : "")
                           : "--"
                    valueColor: (pg.live && pg.live.regen_act === 1) ? "#F09B4B" : "#5BD17A"
                    src: "PID 0x8B"
                }
                NdgRow {
                    label: "DPF Differenzdruck"
                    value: (pg.live && pg.live.dpf_dp_hpa !== undefined) ? (pg.f1(pg.live.dpf_dp_hpa, 1) + " hPa") : "--"
                    src: "PID 0x7A"
                }
                NdgRow {
                    label: "Abgas-Temp EGT 1 / 2 (Turbo / vor DPF)"
                    value: (pg.live && (pg.live.egt1 !== undefined || pg.live.egt2 !== undefined))
                           ? (pg.f1(pg.live.egt1, 0) + " °C  /  " + pg.f1(pg.live.egt2, 0) + " °C") : "--"
                    src: "PID 0x78"
                }
                NdgRow {
                    label: "Abgas-Temp EGT 3 / 4 (nach DPF / SCR)"
                    value: (pg.live && (pg.live.egt3 !== undefined || pg.live.egt4 !== undefined))
                           ? (pg.f1(pg.live.egt3, 0) + " °C  /  " + pg.f1(pg.live.egt4, 0) + " °C") : "--"
                    src: "PID 0x78"
                }
                NdgRow {
                    label: "Abgasmassenstrom"
                    value: (pg.live && pg.live.exh_kgh !== undefined) ? (pg.f1(pg.live.exh_kgh, 1) + " kg/h") : "--"
                    src: "PID 0x9E"
                }
                NdgRow {
                    label: "AGR-Ventil (EGR)"
                    value: (pg.live && pg.live.egr_pct !== undefined) ? (pg.f1(pg.live.egr_pct, 0) + " %") : "--"
                    src: "PID 0x69"
                }
            }
        }

        // Right card: 48V MHEV BMS + 7-DCT + OBD Motor values
        NdgCard {
            x: parent.halfW + 14; y: 60; width: parent.halfW; height: parent.height - 60
            title: "48 V BMS · 7-DCT · Motor-OBD"
            note: (pg.live && pg.live.bms_ok) ? ("BMS600PD · 7-DCT (0x7E1)") : "0x7E4 / 0x7E1 / 0x7E0"

            Column {
                x: 0; y: 0; width: parent.width; spacing: 8
                NdgRow {
                    label: "48 V Startergenerator (MHSG)"
                    property real bkw: (pg.live && pg.live.bms_kw !== undefined) ? Number(pg.live.bms_kw)
                                       : ((pg.live && pg.live.bms_v !== undefined && pg.live.bms_curr_a !== undefined)
                                          ? (Number(pg.live.bms_v) * Number(pg.live.bms_curr_a) * 0.001) : NaN)
                    value: isNaN(bkw) ? "--"
                           : (bkw <= -0.75
                              ? ("BOOST " + Math.abs(bkw).toFixed(2) + " kW (+" + (Math.abs(bkw) * 1.35962).toFixed(1) + " PS)")
                              : (bkw >= 0.25
                                 ? ("REKU +" + bkw.toFixed(2) + " kW")
                                 : ((bkw >= 0 ? "+" : "") + bkw.toFixed(2) + " kW · LDC Bordnetz")))
                    valueColor: isNaN(bkw) ? "#8A8F96" : (bkw <= -0.75 ? "#4FC3F7" : (bkw >= 0.25 ? "#5BD17A" : "#F0F1F2"))
                    src: "U×I 0x7E4"
                }
                NdgRow {
                    label: "48 V Batterie SOC · SOH"
                    value: (pg.live && pg.live.bms_soc !== undefined)
                           ? (pg.f1(pg.live.bms_soc, 1) + " %" + (pg.live.bms_soh !== undefined ? ("  ·  SOH " + pg.f1(pg.live.bms_soh, 1) + " %") : ""))
                           : ((pg.live && pg.live.bms_ok) ? "Online" : "nicht erreichbar")
                    valueColor: (pg.live && pg.live.bms_ok) ? "#5BD17A" : "#8A8F96"
                    src: "220200"
                }
                NdgBarMeter {
                    width: parent.width
                    value: (pg.live && pg.live.bms_soc !== undefined) ? pg.live.bms_soc : 0
                    max: 100; fill: "#5BD17A"
                }
                NdgRow {
                    label: "48 V Pack · Strom · Temp"
                    value: (pg.live && pg.live.bms_v !== undefined)
                           ? (pg.f1(pg.live.bms_v, 2) + " V"
                              + (pg.live.bms_curr_a !== undefined ? ("  ·  " + (pg.live.bms_curr_a > 0 ? "+" : "") + pg.f1(pg.live.bms_curr_a, 1) + " A") : "")
                              + (pg.live.bms_temp !== undefined ? ("  ·  " + pg.f1(pg.live.bms_temp, 1) + " °C") : ""))
                           : "--"
                    src: "220200/04"
                }
                NdgRow {
                    label: "12S Zellen Min / Max (Drift)"
                    value: (pg.live && pg.live.bms_cmin !== undefined)
                           ? (Number(pg.live.bms_cmin).toFixed(3) + " / " + Number(pg.live.bms_cmax).toFixed(3) + " V (" + pg.live.bms_cdelta_mv + " mV)")
                           : "--"
                    valueColor: (pg.live && pg.live.bms_cdelta_mv > 60) ? "#F09B4B" : "#F0F1F2"
                    src: "220203"
                }
                NdgRow {
                    label: "7-DCT Kupplung K1 / K2 · TCU"
                    value: (pg.live && pg.live.dct_ok)
                           ? (pg.live.dct_k1 + " °C  /  " + pg.live.dct_k2 + " °C"
                              + (pg.live.dct_tcu !== undefined ? ("  ·  " + pg.live.dct_tcu + " °C") : ""))
                           : "--"
                    valueColor: (pg.live && pg.live.dct_ok && (pg.live.dct_k1 >= 220 || pg.live.dct_k2 >= 220))
                                ? "#F06A5B"
                                : ((pg.live && pg.live.dct_ok && (pg.live.dct_k1 >= 160 || pg.live.dct_k2 >= 160)) ? "#D9A441" : "#F0F1F2")
                    src: "7E1 2201A5"
                }
                NdgRow {
                    label: "Ladedruck Ist / Soll · Raildruck"
                    value: (pg.live && (pg.live.boost_act !== undefined || pg.live.rail_bar !== undefined))
                           ? ((pg.live.boost_act !== undefined ? (pg.f1(pg.live.boost_act, 2) + "/" + pg.f1(pg.live.boost_cmd, 2) + " bar") : "--")
                              + "  ·  "
                              + (pg.live.rail_bar !== undefined ? (Math.round(pg.live.rail_bar) + " bar") : "--"))
                           : "--"
                    src: "0x70 / 0x59"
                }
                NdgRow {
                    label: "MAF · Verbrauch · ECU-Spannung"
                    value: (pg.live && (pg.live.maf_gs !== undefined || pg.live.fuel_lh !== undefined || pg.live.ecu_v !== undefined))
                           ? (pg.f1(pg.live.maf_gs, 1) + " g/s · " + pg.f1(pg.live.fuel_lh, 2) + " L/h · " + pg.f1(pg.live.ecu_v, 2) + " V") : "--"
                    src: "10/5E/42"
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14
                    text: "Tipp: „UDS-Dump auf USB“ speichert rohe ECM/TCU/BMS-Antworten als uds_probe.txt."
                }
            }
        }
    }

    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
