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
    // ================= tab 0: Overview — live animated scene (hub FAST feed, 100 ms) + smoothed readouts =================
    property var f: hub ? hub.f : ({})
    property bool eng: f.acc > 0
    // EMA-smoothed radar & speed values (updated at 10 Hz, latched to display every 300 ms to eliminate digit flicker)
    property bool _hadObj: false
    property real sLead: 0
    property real sRel: 0
    property real sDist: 120
    property real sHw: 0
    property real sSpd: 0
    property real sTtc: 0
    property real dLead: 0
    property real dRel: 0
    property real dDist: 120
    property real dHw: 0
    property real dSpd: 0
    property real dTtc: 0
    property bool _spdInit: false

    function _ema(cur, next, a) { return cur + (next - cur) * a }
    function _latchDisp() {
        pg.dLead = pg.sLead; pg.dRel = pg.sRel; pg.dDist = pg.sDist
        pg.dHw = pg.sHw; pg.dSpd = pg.sSpd; pg.dTtc = pg.sTtc
    }
    onFChanged: {
        if (!f || f.T === undefined) return
        if (f.spd !== undefined) {
            if (!pg._spdInit) { pg.sSpd = f.spd; pg.dSpd = f.spd; pg._spdInit = true }
            else pg.sSpd = pg._ema(pg.sSpd, f.spd, 0.25)
        }
        if (f.obj === 1) {
            var ld = f.lead || 0, rl = f.rel || 0, ds = f.dist || 0, hw = f.hw || 0, tc = f.ttc || 0
            if (!pg._hadObj) {
                pg._hadObj = true
                pg.sLead = ld; pg.sRel = rl; pg.sDist = ds; pg.sHw = hw; pg.sTtc = tc
                pg._latchDisp()
            } else {
                pg.sLead = pg._ema(pg.sLead, ld, 0.18)
                pg.sRel  = pg._ema(pg.sRel,  rl, 0.18)
                pg.sDist = pg._ema(pg.sDist, ds, 0.26)
                pg.sHw   = (hw > 0) ? (pg.sHw > 0 ? pg._ema(pg.sHw, hw, 0.18) : hw) : 0
                pg.sTtc  = (tc > 0) ? (pg.sTtc > 0 ? pg._ema(pg.sTtc, tc, 0.22) : tc) : 0
            }
        } else {
            pg._hadObj = false
            pg.sDist = 120; pg.sHw = 0; pg.sTtc = 0
        }
    }
    Timer { interval: 300; running: pg.visible && pg.tab === 0; repeat: true; onTriggered: pg._latchDisp() }

    property real dist: f.obj ? Math.min(pg.sDist, 120) : 120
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
                property real hw: pg.dHw
                property real leadY: scene.yOf(pg.dist) + 22
                x: scene.width / 2 - 42
                y: leadY
                width: 84
                height: Math.max(0, (scene.yBot - 10) - leadY)
                radius: 10
                color: (pg.dTtc > 0 && pg.dTtc < 3.0) || (hw > 0 && hw < 1.0) ? "#30F06A5B"
                       : ((hw > 0 && hw < 1.8) ? "#28E5B24C" : "#225BD17A")
                Behavior on color { ColorAnimation { duration: 180 } }
            }
            // lead vehicle with smoothed speed + distance + delta badge
            Rectangle {
                id: lead; visible: pg.f.obj === 1; width: 112; height: 52; radius: 14
                x: scene.width / 2 - width / 2 + Math.max(-140, Math.min(140, -(pg.f.olat || 0) * 50)); y: scene.yOf(pg.dist) - height / 2
                Behavior on y { NumberAnimation { duration: 140 } }
                Behavior on x { NumberAnimation { duration: 140 } }
                color: (pg.dRel < -10 || (pg.dTtc > 0 && pg.dTtc < 3.0)) ? "#5E231E" : "#1F3957"
                border.color: (pg.dRel < -10 || (pg.dTtc > 0 && pg.dTtc < 3.0)) ? "#F06A5B" : "#64B5F6"; border.width: 2
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 5; color: "#FFFFFF"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
                       text: pg.f.lead !== undefined ? Math.round(pg.dLead) + " km/h" : "--" }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 28; color: "#B8C7D9"; font.family: "HKMC_FONT_R"; font.pixelSize: 14
                       text: (pg.f.dist !== undefined ? pg.dDist.toFixed(0) + " m" : "") + (pg.dHw > 0 ? (" · " + pg.dHw.toFixed(1) + " s") : "") }
                Text { anchors.top: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; anchors.topMargin: 3; font.family: "HKMC_FONT_B"; font.pixelSize: 14
                       color: pg.dRel < -5 ? "#F06A5B" : (pg.dRel > 3 ? "#5BD17A" : "#9AA7BA")
                       text: pg.f.rel !== undefined ? ((pg.dRel >= 0 ? "+" : "") + Math.round(pg.dRel) + " km/h") : "" }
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
        // ---- right column (full width, History removed): Lead Vehicle Hero + Cruise & Lane Assist ----
        Column {
            id: rightCol
            x: 576; y: 0; width: parent.width - 576; height: parent.height; spacing: 14
            // Hero card: Lead vehicle speed, distance, headway, ego speed & TTC (smoothed for calm readability)
            Rectangle {
                width: rightCol.width; height: 248; radius: 20; color: "#141923"
                border.color: (pg.f.obj === 1 && ((pg.dTtc > 0 && pg.dTtc < 3.0) || (pg.dHw > 0 && pg.dHw < 1.0))) ? "#F06A5B"
                              : (pg.f.obj === 1 ? "#64B5F6" : "#24FFFFFF"); border.width: pg.f.obj === 1 ? 2 : 1
                Text { x: 22; y: 16; color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "VORDERMANN · RADAR" }
                Rectangle {
                    visible: pg.f.obj === 1 && pg.dTtc > 0 && pg.dTtc < 5.0
                    anchors.right: parent.right; anchors.rightMargin: 20; y: 12
                    width: 112; height: 30; radius: 15; color: "#4A1D19"; border.color: "#F06A5B"; border.width: 1
                    Text { anchors.centerIn: parent; color: "#F06A5B"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "TTC " + pg.dTtc.toFixed(1) + " s" }
                }
                Row {
                    x: 22; y: 46; spacing: 18
                    Text {
                        color: pg.f.obj === 1 ? "#F4F7FA" : "#444B58"
                        font.family: "HKMC_FONT_B"; font.pixelSize: 78
                        text: pg.f.obj === 1 ? String(Math.round(pg.dLead)) : "--"
                    }
                    Column {
                        y: 16; spacing: 4
                        Text { color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 26; text: "km/h" }
                        Text {
                            color: pg.dRel < -5 ? "#F06A5B" : (pg.dRel > 3 ? "#5BD17A" : "#A3AEBE")
                            font.family: "HKMC_FONT_B"; font.pixelSize: 21
                            text: pg.f.obj === 1 ? ("Δ " + (pg.dRel >= 0 ? "+" : "") + Math.round(pg.dRel) + " km/h") : "kein Ziel erfasst"
                        }
                    }
                }
                // 3 spacious metric pills: Abstand, Zeitabstand, Ego Speed
                Row {
                    x: 22; y: 152; width: parent.width - 44; spacing: 12
                    property real pw: Math.floor((width - 24) / 3)
                    Rectangle {
                        width: parent.pw; height: 78; radius: 16; color: "#1A212E"; border.color: "#2B3548"; border.width: 1
                        Text { x: 16; y: 10; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Abstand" }
                        Text { x: 16; y: 34; color: "#F4F7FA"; font.family: "HKMC_FONT_B"; font.pixelSize: 30
                               text: pg.f.obj === 1 ? (pg.dDist.toFixed(1) + " m") : "--" }
                    }
                    Rectangle {
                        width: parent.pw; height: 78; radius: 16; color: "#1A212E"
                        property real hw: pg.dHw
                        border.color: (pg.f.obj === 1 && hw > 0 && hw < 1.0) ? "#F06A5B" : ((pg.f.obj === 1 && hw > 0 && hw < 1.8) ? "#E5B24C" : "#2B3548")
                        border.width: (pg.f.obj === 1 && hw > 0 && hw < 1.8) ? 2 : 1
                        Text { x: 16; y: 10; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Zeitabstand" }
                        Text { x: 16; y: 34; font.family: "HKMC_FONT_B"; font.pixelSize: 30
                               color: (pg.f.obj === 1 && hw > 0 && hw < 1.0) ? "#F06A5B" : ((pg.f.obj === 1 && hw > 0 && hw < 1.8) ? "#E5B24C" : "#5BD17A")
                               text: (pg.f.obj === 1 && hw > 0) ? (hw.toFixed(1) + " s") : "--" }
                    }
                    Rectangle {
                        width: parent.pw; height: 78; radius: 16; color: "#1A212E"; border.color: "#2B3548"; border.width: 1
                        Text { x: 16; y: 10; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Eigene Geschw." }
                        Text { x: 16; y: 34; color: "#90CAF9"; font.family: "HKMC_FONT_B"; font.pixelSize: 30
                               text: pg.f.spd !== undefined ? (Math.round(pg.dSpd) + " km/h") : "--" }
                    }
                }
            }
            // Bottom row: Tempomat (SCC) & Spurhalte-Assistent side-by-side
            Row {
                width: rightCol.width; height: Math.max(210, rightCol.height - 262); spacing: 14
                property real cw: Math.floor((width - 14) / 2)
                Rectangle {
                    width: parent.cw; height: parent.height; radius: 20; color: "#141923"
                    border.color: pg.eng ? "#5BD17A" : "#24FFFFFF"; border.width: pg.eng ? 2 : 1
                    Text { x: 20; y: 16; color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "TEMPOMAT (SCC)" }
                    Text { x: 20; y: 48; color: "#F4F7FA"; font.family: "HKMC_FONT_B"; font.pixelSize: 54
                           text: (pg.f.vset > 0 && pg.f.vset < 255) ? (pg.f.vset + " km/h") : "--" }
                    Text { x: 20; y: 118; color: pg.eng ? "#5BD17A" : "#8A97AA"; font.family: "HKMC_FONT_B"; font.pixelSize: 22
                           text: pg.eng ? ["▲ BESCHLEUNIGT", "● HÄLT TEMPO", "▼ BREMST", "STANDBY"][(pg.f.phase || 0) & 3] : (pg.f.acc_main ? "BEREIT" : "AUS") }
                    Text { x: 20; y: parent.height - 54; color: "#7B8798"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Abstandsstufe" }
                    Row { x: 20; y: parent.height - 28; width: parent.width - 40; spacing: 10
                        Repeater { model: 4
                            Rectangle { width: Math.floor((parent.width - 30) / 4); height: 12; radius: 6; color: index < (pg.f.gap || 0) ? "#5BD17A" : "#262D3B" } } }
                }
                Rectangle {
                    width: parent.cw; height: parent.height; radius: 20; color: "#141923"
                    border.color: pg.f.lfa ? "#5BD17A" : "#24FFFFFF"; border.width: pg.f.lfa ? 2 : 1
                    Column { x: 20; y: 16; width: parent.width - 40; spacing: 12
                        Text { color: "#8D99AE"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "SPURHALTE-ASSISTENT" }
                        Text { width: parent.width; elide: Text.ElideRight; color: pg.f.lfa ? "#5BD17A" : "#CBD5E4"; font.family: "HKMC_FONT_B"; font.pixelSize: 28; text: pg.f.lfa ? "AKTIV" : "Bereit" }
                        Text { width: parent.width; elide: Text.ElideRight; color: "#A3B0C2"; font.family: "HKMC_FONT_R"; font.pixelSize: 19; text: (pg.a.lfa_n || 0) + " Eingriffe · " + (pg.a.lfa_s || 0) + " s" }
                        Text { width: parent.width; elide: Text.ElideRight; color: (pg.a.syswarn || pg.f.ldwl || pg.f.ldwr) ? "#F0B37A" : "#7B8798"; font.family: "HKMC_FONT_R"; font.pixelSize: 18
                               text: ((pg.f.ldwl || pg.f.ldwr) ? ("⚠ SPURVERLASSEN " + (pg.f.ldwl ? "LINKS" : "RECHTS")) : ("System " + (pg.a.ldws !== undefined ? pg.a.ldws : "-") + " · Warnung " + (pg.a.syswarn || 0))) }
                        Text { width: parent.width; elide: Text.ElideRight; color: "#8D99AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 18; text: "Lenkwinkel: " + (pg.f.steer !== undefined ? (Math.abs(pg.f.steer) < 0.5 ? "0°" : Math.abs(pg.f.steer).toFixed(0) + "° " + (pg.f.steer > 0 ? "L" : "R")) : "--") }
                    }
                }
            }
        }
    }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: (pg.hub ? pg.hub.status() : "") + (pg.fresh ? "" : "  ·  no ADAS data yet (can1 0x420/0x340)") + "  ·  cruise phase = inferred from SCC12" }
}
