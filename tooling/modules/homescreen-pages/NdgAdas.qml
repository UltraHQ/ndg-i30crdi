// ADAS monitor: live Smart Cruise / lane assist state + event history, from ndg_canrx's /tmp/.ndg_adas.json
// (can1 C-CAN mirror, opendbc layouts that matched the drive). Receive-only. Events are also stamped into
// the session recording (can_all.log "# ADAS ..." lines), so the history survives on the stick.
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    function lbl(s) { return hub ? hub.dl(s) : s }           // debug_labels: technical detail only in debug builds
    property var a: ({})
    function load() {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) { try { var o = JSON.parse(x.responseText); if (o) pg.a = o } catch (e) {} } }
        try { x.open("GET", "file:///tmp/.ndg_adas.json", true); x.send() } catch (e) {}
    }
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: pg.load() }   // history + counters (live numbers come from hub.f)
    property bool fresh: a.T !== undefined && (Date.now() / 1000 - a.T) < 5
    property int tab: 0
    // ---- "All signals": every decoded signal of every ADAS / chassis frame, live (explorer feed, 500 ms) ----
    NdgCanData { id: cd; interval: 500; active: pg.tab === 1 }
    property var frames: [ ["1:420", "SCC11 · Smart Cruise state / radar target"], ["1:421", "SCC12 · cruise control request"],
                           ["1:340", "LKAS11 · lane keeping / LDW / HBA"], ["1:53E", "LKAS12 · traffic sign (TSR)"],
                           ["1:38D", "FCA11 · forward collision assist (raw)"], ["1:251", "MDPS12 · steering torque"],
                           ["1:381", "MDPS11 · steering motor"], ["1:2B0", "SAS11 · steering angle"], ["1:220", "ESP12 · yaw / accel"],
                           ["1:4F1", "CLU11 · cluster speed + cruise buttons"], ["1:394", "TCS13 · standstill / brake"], ["1:386", "WHL_SPD11 · wheel speeds"] ]
    property var lastv: ({})          // "key/name" -> [value, changedAtMs]
    function sigs(key) {              // [[name, value, unit, changedRecently]] from the best (hyundai / ours / vendor) candidate
        var e = cd.db[key], r = cd.row(key); if (!e || !r) return []
        var out = [], now = Date.now()
        for (var i = 0; i < e.s.length; i++) {
            var ci = e.s[i][3], src = (ci >= 0 && e.c[ci]) ? String(e.c[ci][0]) : ""
            if (src !== "" && src.indexOf("hyundai_can") < 0 && src.indexOf("2015_ccan") < 0 && src.indexOf("ours") < 0 && src.indexOf("vendor") < 0) continue
            var v = r[12] ? r[12][i] : null, k = key + "/" + e.s[i][0], l = pg.lastv[k]
            if (!l || l[0] !== v) { pg.lastv[k] = [v, l ? now : 0]; l = pg.lastv[k] }
            out.push([e.s[i][0], v === null || v === undefined ? "--" : (Math.round(Number(v) * 100) / 100), e.s[i][1], now - l[1] < 3000])
        }
        return out
    }
    function onoff(v, on, off) { return v === undefined ? "--" : (v ? on : off) }

    Text { x: 0; y: 0; text: "ADAS"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 34 }
    // fast CAN data never seen on this car (hub.fastNote(), ndg_canrx FAST_SEEN 0): the subtitle becomes a short amber note
    Text { x: 110; y: 12; width: pg.width - 420 - 110 - 12; elide: Text.ElideRight; property string fn: pg.hub ? pg.hub.fastNote() : ""
           text: fn !== "" ? fn : pg.lbl("Smart Cruise · lane assist · history (can1, 10 Hz, receive-only)"); color: fn !== "" ? "#D9A441" : "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: fn !== "" ? 18 : 20 }
    NdgTabRow { x: pg.width - 420; y: 4; tabs: ["Overview", "All signals"]; current: pg.tab; pillW: 200; onPicked: pg.tab = i }
    // ---------------- tab 1: all signals ----------------
    Flickable {
        id: sigF
        visible: pg.tab === 1; x: 0; y: 52; width: pg.width; height: pg.height - 82; clip: true
        contentWidth: width; contentHeight: flow.height + 20
        Flow {
            id: flow; width: parent.width; spacing: 10
            Repeater {
                model: pg.frames
                Rectangle {
                    id: sigCard
                    property string key: modelData[0]
                    property var rowd: cd.row(key)
                    property var ss: (cd.rows && cd.db) ? pg.sigs(key) : []
                    width: (pg.width - 30) / 4; height: 40 + ss.length * 21 + 8; radius: 10; color: "#16181C"; border.color: "#2A2C31"
                    Text { x: 10; y: 6; width: parent.width - 20; elide: Text.ElideRight; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 16
                           text: pg.lbl("0x" + key.split(":")[1] + "  " + modelData[1]) }
                    Text { x: 10; y: 24; width: parent.width - 20; elide: Text.ElideRight; color: "#565B62"; font.family: "HKMC_FONT_R"; font.pixelSize: 12
                           text: parent.rowd ? (parent.rowd[6] + "  ·  " + parent.rowd[4] + "/s") : "not seen yet" }
                    Column { x: 10; y: 40; width: sigCard.width - 20
                        Repeater { model: sigCard.ss
                            // sigCard, not parent: a delegate has no parent while the Repeater rebuilds it (was "width of null" x2400)
                            Item { width: sigCard.width - 20; height: 21
                                Text { width: parent.width * 0.64; elide: Text.ElideRight; color: modelData[3] ? "#F0B37A" : "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: modelData[0] }
                                Text { anchors.right: parent.right; color: modelData[3] ? "#F0B37A" : "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 14
                                       text: modelData[1] + (modelData[2] ? " " + modelData[2] : "") } } } }
                }
            }
        }
    }

    NdgScrollHint { flick: sigF; visible: pg.tab === 1 && can }
    // ================= tab 0: Overview — live animated scene (hub FAST feed, 100 ms) + history =================
    property var f: hub ? hub.f : ({})
    property bool eng: f.acc > 0
    property real dist: f.obj ? Math.min(f.dist, 120) : 120
    function tqW(v) { return Math.min(1, Math.abs(v || 0) / 3) }     // +-3 Nm full scale
    Item {
        visible: pg.tab === 0; x: 0; y: 52; width: pg.width; height: pg.height - 82
        // ---- road scene ----
        Rectangle {
            id: scene; x: 0; y: 0; width: 560; height: parent.height; radius: 16; color: "#101215"; border.color: pg.eng ? "#2F6E42" : "#24272C"
            clip: true
            // NOT "top": Item.top is a FINAL property in Qt 5.4 ("Cannot override FINAL property" -> page failed to load)
            property real yTop: 30; property real yBot: height - 120
            function yOf(m) { return yBot - (yBot - yTop) * Math.sqrt(m / 120) }     // sqrt scale: near metres get more room
            // lane lines (perspective-ish trapezoid); amber flash on lane departure, green while lane assist steers
            Repeater { model: [-1, 1]
                Rectangle {
                    id: laneR
                    property bool warn: modelData < 0 ? pg.f.ldwl > 0 : pg.f.ldwr > 0
                    property bool blink: false
                    opacity: warn && blink ? 0.2 : 1
                    width: 8; height: scene.yBot - scene.yTop + 40; radius: 4; y: scene.yTop - 10
                    x: scene.width / 2 + modelData * 150 - 4
                    rotation: modelData * -8; transformOrigin: Item.Bottom
                    color: warn ? "#F0A040" : (pg.f.lfa ? "#4CC26A" : "#3A3E44")
                    Behavior on color { ColorAnimation { duration: 150 } }
                    // Timer flash (was SequentialAnimation with running: parent.warn - "parent" there is the scene, so it never ran,
                    // "Unable to assign [undefined] to bool"); a Timer also repaints where the animation driver stalls (VM)
                    Timer { interval: 200; repeat: true; running: laneR.warn; onTriggered: laneR.blink = !laneR.blink; onRunningChanged: laneR.blink = false }
                }
            }
            // distance rings
            Repeater { model: [10, 30, 60, 100]
                Item { y: scene.yOf(modelData); width: scene.width; height: 1
                    Rectangle { x: 40; width: scene.width - 80; height: 1; color: "#1F2226" }
                    Text { x: 8; y: -8; color: "#3E4248"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: modelData + " m" } } }
            // dynamic safety corridor between ego and lead vehicle (green >=1.8s, amber 1.0..1.8s, red <1.0s)
            Rectangle {
                visible: pg.f.obj === 1
                property real hw: pg.f.hw || 0
                property real leadY: scene.yOf(pg.dist) + 22
                x: scene.width / 2 - 42
                y: leadY
                width: 84
                height: Math.max(0, (scene.yBot - 10) - leadY)
                radius: 10
                color: (pg.f.ttc > 0 && pg.f.ttc < 3.0) || (hw > 0 && hw < 1.0) ? "#30F06A5B"
                       : ((hw > 0 && hw < 1.8) ? "#28E5B24C" : "#225BD17A")
                Behavior on color { ColorAnimation { duration: 180 } }
            }
            // lead vehicle with live speed + distance + delta badge
            Rectangle {
                id: lead; visible: pg.f.obj === 1; width: 112; height: 52; radius: 14
                x: scene.width / 2 - width / 2 + Math.max(-140, Math.min(140, -(pg.f.olat || 0) * 50)); y: scene.yOf(pg.dist) - height / 2
                Behavior on y { NumberAnimation { duration: 120 } }
                Behavior on x { NumberAnimation { duration: 120 } }
                color: (pg.f.rel < -10 || (pg.f.ttc > 0 && pg.f.ttc < 3.0)) ? "#5E231E" : "#1F3957"
                border.color: (pg.f.rel < -10 || (pg.f.ttc > 0 && pg.f.ttc < 3.0)) ? "#F06A5B" : "#64B5F6"; border.width: 2
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 5; color: "#FFFFFF"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
                       text: pg.f.lead !== undefined ? Math.round(pg.f.lead) + " km/h" : "--" }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 28; color: "#B8C7D9"; font.family: "HKMC_FONT_R"; font.pixelSize: 14
                       text: (pg.f.dist !== undefined ? pg.f.dist.toFixed(0) + " m" : "") + (pg.f.hw > 0 ? (" · " + pg.f.hw.toFixed(1) + " s") : "") }
                Text { anchors.top: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; anchors.topMargin: 3; font.family: "HKMC_FONT_B"; font.pixelSize: 14
                       color: pg.f.rel < -5 ? "#F06A5B" : (pg.f.rel > 3 ? "#5BD17A" : "#9AA7BA")
                       text: pg.f.rel !== undefined ? ((pg.f.rel >= 0 ? "+" : "") + pg.f.rel.toFixed(0) + " km/h") : "" }
            }
            Text { visible: !pg.f.obj; anchors.horizontalCenter: parent.horizontalCenter; y: scene.yTop + 10; color: "#4A5260"; font.family: "HKMC_FONT_R"; font.pixelSize: 17; text: "Freie Fahrt · kein Vordermann" }
            // our car
            // steer is SAS_Angle, + = LEFT (drive-checked: steer > 60 deg -> right-rear wheel faster, i.e. a left
            // turn, 201/201 vs 381/381 samples). QML rotation is clockwise-positive, so a left turn needs a NEGATIVE rotation
            // (the old "+steer/15" pointed the car right when the wheel turned left). Same convention as the Speed page.
            Item { id: ego; width: 64; height: 100; x: scene.width / 2 - 32; y: scene.yBot - 10
                   property real rw: Math.max(-30, Math.min(30, (pg.f.steer || 0) / 15))     // road-wheel angle, ~15:1
                   rotation: -ego.rw * 0.4; Behavior on rotation { NumberAnimation { duration: 90 } }
                // front wheels steer with the road-wheel angle, rear wheels fixed
                Repeater { model: [[-8, 10, true], [60, 10, true], [-8, 66, false], [60, 66, false]]
                    Rectangle { x: modelData[0]; y: modelData[1]; width: 12; height: 24; radius: 4; color: "#3A3E44"
                                rotation: modelData[2] ? -ego.rw : 0; Behavior on rotation { NumberAnimation { duration: 90 } } } }
                Rectangle { anchors.fill: parent; radius: 18; color: "#1E2228"; border.color: pg.eng ? "#5BD17A" : "#565B62"; border.width: 3 }
                Rectangle { x: 12; y: 18; width: 40; height: 18; radius: 5; color: "#2A2D33" } }       // windscreen (front = up)
            // torque bars: assist (green) vs you (blue), centre = 0, left/right
            Item { x: 40; y: scene.height - 34; width: scene.width - 80; height: 26
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 2; height: parent.height; color: "#3A3E44" }
                Rectangle { y: 0; height: 11; radius: 5; color: "#4CC26A"
                            width: pg.tqW(pg.f.lkastq) * parent.width / 2; x: (pg.f.lkastq || 0) >= 0 ? parent.width / 2 - width : parent.width / 2
                            Behavior on width { NumberAnimation { duration: 90 } } }
                Rectangle { y: 14; height: 11; radius: 5; color: "#5A9BE0"
                            width: pg.tqW(pg.f.drvtq) * parent.width / 2; x: (pg.f.drvtq || 0) >= 0 ? parent.width / 2 - width : parent.width / 2
                            Behavior on width { NumberAnimation { duration: 90 } } }
                Text { x: 0; y: -18; color: "#4CC26A"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: "assist " + (pg.f.lkastq || 0).toFixed(2) + " Nm" }
                Text { anchors.right: parent.right; y: -18; color: "#5A9BE0"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: "you " + (pg.f.drvtq || 0).toFixed(2) + " Nm" } }
        }
        // ---- center column: Lead Vehicle Speed Hero + Cruise & Lane Assist ----
        Column {
            x: 576; y: 0; width: 320; spacing: 12
            // Hero card: Lead vehicle speed, distance, headway & TTC
            Rectangle {
                width: 320; height: 218; radius: 18; color: "#151922"
                border.color: (pg.f.obj === 1 && ((pg.f.ttc > 0 && pg.f.ttc < 3.0) || (pg.f.hw > 0 && pg.f.hw < 1.0))) ? "#F06A5B"
                              : (pg.f.obj === 1 ? "#3A6EA5" : "#252A34"); border.width: pg.f.obj === 1 ? 2 : 1
                Text { x: 16; y: 12; color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 15; text: "VORDERMANN · RADAR" }
                Rectangle {
                    visible: pg.f.obj === 1 && pg.f.ttc > 0 && pg.f.ttc < 5.0
                    anchors.right: parent.right; anchors.rightMargin: 14; y: 10
                    width: 86; height: 24; radius: 12; color: "#4A1D19"; border.color: "#F06A5B"; border.width: 1
                    Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 13; text: "TTC " + (pg.f.ttc || 0).toFixed(1) + " s" }
                }
                Text {
                    x: 16; y: 38
                    color: pg.f.obj === 1 ? "#F4F7FA" : "#444B58"
                    font.family: "HKMC_FONT_B"; font.pixelSize: 66
                    text: pg.f.obj === 1 ? String(Math.round(pg.f.lead || 0)) : "--"
                }
                Text {
                    x: 150; y: 68; color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 22
                    text: "km/h"
                }
                Text {
                    x: 150; y: 94
                    color: pg.f.rel < -5 ? "#F06A5B" : (pg.f.rel > 3 ? "#5BD17A" : "#A3AEBE")
                    font.family: "HKMC_FONT_B"; font.pixelSize: 18
                    text: pg.f.obj === 1 ? ("Δ " + (pg.f.rel >= 0 ? "+" : "") + (pg.f.rel || 0).toFixed(0) + " km/h") : "kein Ziel"
                }
                // Distance & Headway pills
                Row {
                    x: 16; y: 134; spacing: 10
                    Rectangle {
                        width: 138; height: 68; radius: 14; color: "#1C222E"; border.color: "#2B3342"; border.width: 1
                        Text { x: 12; y: 8; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: "Abstand" }
                        Text { x: 12; y: 28; color: "#F4F7FA"; font.family: "HKMC_FONT_B"; font.pixelSize: 26
                               text: pg.f.obj === 1 ? (pg.f.dist.toFixed(1) + " m") : "--" }
                    }
                    Rectangle {
                        width: 138; height: 68; radius: 14; color: "#1C222E"
                        property real hw: pg.f.hw || 0
                        border.color: (pg.f.obj === 1 && hw > 0 && hw < 1.0) ? "#F06A5B" : ((pg.f.obj === 1 && hw > 0 && hw < 1.8) ? "#E5B24C" : "#2B3342")
                        border.width: (pg.f.obj === 1 && hw > 0 && hw < 1.8) ? 2 : 1
                        Text { x: 12; y: 8; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 13; text: "Zeitabstand" }
                        Text { x: 12; y: 28; font.family: "HKMC_FONT_B"; font.pixelSize: 26
                               color: (pg.f.obj === 1 && hw > 0 && hw < 1.0) ? "#F06A5B" : ((pg.f.obj === 1 && hw > 0 && hw < 1.8) ? "#E5B24C" : "#5BD17A")
                               text: (pg.f.obj === 1 && hw > 0) ? (hw.toFixed(1) + " s") : "--" }
                    }
                }
            }
            // Cruise & Gap compact card
            Rectangle {
                width: 320; height: 132; radius: 18; color: "#151922"
                border.color: pg.eng ? "#3FA55E" : "#252A34"; border.width: pg.eng ? 2 : 1
                Text { x: 16; y: 12; color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 14; text: "TEMPOMAT (SCC)" }
                Text { x: 16; y: 34; color: "#F4F7FA"; font.family: "HKMC_FONT_B"; font.pixelSize: 44
                       text: (pg.f.vset > 0 && pg.f.vset < 255) ? (pg.f.vset + " km/h") : "--" }
                Text { anchors.right: parent.right; anchors.rightMargin: 16; y: 48
                       color: pg.eng ? "#5BD17A" : "#8A8F96"; font.family: "HKMC_FONT_B"; font.pixelSize: 17
                       text: pg.eng ? ["▲ BESCHL.", "● HÄLT", "▼ BREMST", "STANDBY"][(pg.f.phase || 0) & 3] : (pg.f.acc_main ? "BEREIT" : "AUS") }
                Row { x: 16; y: 100; spacing: 8
                    Repeater { model: 4
                        Rectangle { width: 66; height: 10; radius: 5; color: index < (pg.f.gap || 0) ? "#5BD17A" : "#262B36" } } }
            }
            // Lane assist summary card
            Rectangle {
                width: 320; height: 140; radius: 18; color: "#151922"
                border.color: pg.f.lfa ? "#3FA55E" : "#252A34"; border.width: 1
                Column { x: 16; y: 12; width: 288; spacing: 6
                    Text { width: 288; elide: Text.ElideRight; color: pg.f.lfa ? "#5BD17A" : "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 21; text: pg.f.lfa ? "Spurhalte-Assistent AKTIV" : "Spurhalte-Assistent bereit" }
                    Text { width: 288; elide: Text.ElideRight; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 16; text: (pg.a.lfa_n || 0) + " Eingriffe · " + (pg.a.lfa_s || 0) + " s diese Fahrt" }
                    Text { width: 288; elide: Text.ElideRight; color: (pg.a.syswarn || pg.f.ldwl || pg.f.ldwr) ? "#F0B37A" : "#6B7077"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
                           text: ((pg.f.ldwl || pg.f.ldwr) ? ("⚠ SPURVERLASSEN " + (pg.f.ldwl ? "LINKS" : "RECHTS")) : ("System " + (pg.a.ldws !== undefined ? pg.a.ldws : "-") + " · Warnung " + (pg.a.syswarn || 0))) }
                    Text { width: 288; elide: Text.ElideRight; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Lenkwinkel " + (pg.f.steer !== undefined ? (Math.abs(pg.f.steer) < 0.5 ? "0°" : Math.abs(pg.f.steer).toFixed(0) + "° " + (pg.f.steer > 0 ? "L" : "R")) : "--") + " · Ego " + (pg.f.spd !== undefined ? pg.f.spd.toFixed(0) : "--") + " km/h" }
                }
            }
        }
        // ---- history ----
        Rectangle {
            x: 912; y: 0; width: parent.width - 912; height: parent.height; radius: 16; color: "#151922"; border.color: "#252A34"
            Text { x: 16; y: 12; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 20; text: "History" }
            Text { x: 110; y: 16; width: parent.width - 126; elide: Text.ElideRight; color: "#565B62"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: (pg.a.ev ? pg.a.ev.length : 0) + " events · also in can_all.log" }
            ListView {
                id: histL
                x: 16; y: 44; width: parent.width - 32; height: parent.height - 56; clip: true
                model: pg.a.ev ? pg.a.ev.filter(function(e) { return e.indexOf("(inferred)") < 0 }) : []
                delegate: Item { width: parent ? parent.width : 400; height: 30
                    Rectangle { width: 6; height: 6; radius: 3; y: 10
                                color: modelData.indexOf("WARN") >= 0 || modelData.indexOf("FAULT") >= 0 || modelData.indexOf("FCA") >= 0 || modelData.indexOf("departure") >= 0 ? "#F0A040"
                                       : (modelData.indexOf("ENGAGED") >= 0 ? "#5BD17A" : "#565B62") }
                    Text { x: 14; width: parent.width - 14; elide: Text.ElideRight; font.family: "HKMC_FONT_R"; font.pixelSize: 16; color: "#C9CDD2"; text: modelData } }
            }
            NdgScrollHint { flick: histL; bg: "#16181C"; moreText: "More" }
        }
    }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: (pg.hub ? pg.hub.status() : "") + (pg.fresh ? "" : "  ·  no ADAS data yet (can1 0x420/0x340)") + "  ·  cruise phase = inferred from SCC12" }
}
