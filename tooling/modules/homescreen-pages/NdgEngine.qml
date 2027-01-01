// Engine / Oil Temp / Turbo / Diesel & TPMS dashboard for ICE / 1.6 CRDi cars (Hyundai i30 PD, Kia Ceed CD, N cars).
// Receive-only: reads BOTH can0 (vendor 2D gateway 0x15E/0x15F/0x1D1/0x19F/0x1DF) AND can1 (10 Hz C-CAN powertrain
// EMS11 0x316, EMS12 0x329, EMS14 0x545, EMS16 0x260, EMS19 0x492, TCU11/12 0x111/0x112, ESP12 0x220, TPMS11 0x593),
// with optional fallback to vendor AppNModeModel when N Mode is unlocked.
import QtQuick 2.3

Item {
    id: pg
    property var hub: null
    function lbl(s) { return hub ? hub.dl(s) : s }
    function f1(v, d) { return isNaN(v) ? "--" : v.toFixed(d === undefined ? 1 : d) }
    function cVal(k) { return (hub && hub.cOk(k)) ? Number(hub.c[k]) : NaN }
    function cSrc(k) { return (hub && hub.cOk(k) && hub.c[k + "_SRC"]) ? hub.srcTag(hub.c[k + "_SRC"]) : "" }

    // Live slow + fast properties
    property real oilC: NaN
    property real oilPeak: NaN
    property string oilSrc: ""
    property var oilHist: []
    property real coolC: NaN
    property string coolSrc: ""
    property real fuelC: NaN
    property real atfC: NaN
    property real ambC: NaN

    property real rpm: NaN
    property real rpmSmooth: NaN
    property real rpmDisp: NaN
    property real rpmPeak: 0
    property real boostBar: NaN
    property real boostSmooth: NaN
    property real boostDisp: NaN
    property real boostPeak: 0
    property bool hasBoost: !isNaN(boostBar)
    property string boostSrc: ""
    property real tqiPct: NaN
    property real engNm: NaN
    property real engKw: NaN
    property real engPs: NaN
    property real psSmooth: NaN
    property real psDisp: NaN
    property real psPeak: 0
    property real thrPct: NaN
    property real brkBar: NaN
    property int gearCur: 0
    property int gearSel: -1

    property real spd: NaN
    property real latG: NaN
    property real lonG: NaN
    property real peakG: 0
    property real steerDeg: NaN

    property int dpfStat: -1
    property int glowStat: -1
    property real injMg: NaN
    property real injLh: NaN
    property real injL100: NaN
    property real railBar: NaN
    property real railTgt: NaN
    property real railPeak: 0
    property real ibsA: NaN
    property real ibsW: NaN
    property real vb12: NaN
    property real altDuty: NaN
    property real v12Soc: NaN
    property real gasDte: NaN
    property real odoKm: NaN
    property int driveMode: -1

    // 48V MHEV Belt Starter-Generator (MHSG) live power via fast BMS600PD (0x7E4) poller
    // Sign convention from BMS600PD 220204: + = charging/recuperation into 48V pack, - = discharge/E-Boost out of 48V pack
    property bool mhevOk: false
    property real mhevV: NaN
    property real mhevA: NaN
    property real mhevKw: NaN
    property real mhevKwSmooth: NaN
    property real mhevSoc: NaN
    property real mhevTemp: NaN
    property real mhevBoostPeakKw: 0
    property real mhevRegenPeakKw: 0

    function isMhsgBoost() {
        if (!pg.mhevOk || isNaN(pg.mhevKwSmooth)) return false
        var movingOrLoad = (!isNaN(pg.rpm) && pg.rpm > 950) || (!isNaN(pg.thrPct) && pg.thrPct > 6)
        return pg.mhevKwSmooth <= -0.75 && movingOrLoad
    }
    function isMhsgRegen() {
        return pg.mhevOk && !isNaN(pg.mhevKwSmooth) && pg.mhevKwSmooth >= 0.25
    }
    function mhsgText() {
        if (!pg.mhevOk || isNaN(pg.mhevKwSmooth)) return "--"
        var kw = pg.mhevKwSmooth
        var aStr = !isNaN(pg.mhevA) ? ((pg.mhevA >= 0 ? "+" : "") + pg.mhevA.toFixed(0) + " A") : ""
        if (pg.isMhsgBoost()) {
            var bkw = Math.abs(kw)
            var bps = bkw * 1.35962
            return "BOOST " + bkw.toFixed(1) + " kW (+" + bps.toFixed(1) + " PS)"
        }
        if (pg.isMhsgRegen()) {
            return "REKU +" + kw.toFixed(1) + " kW" + (aStr !== "" ? (" (" + aStr + ")") : "")
        }
        return (kw >= 0 ? "+" : "") + kw.toFixed(2) + " kW · " + (aStr !== "" ? aStr : "Bordnetz")
    }
    function mhsgColor() {
        if (!pg.mhevOk || isNaN(pg.mhevKwSmooth)) return "#8A8F96"
        if (pg.isMhsgBoost()) return "#4FC3F7"
        if (pg.isMhsgRegen()) return "#5BD17A"
        return "#D7DADD"
    }
    function kickMhev48() {
        var x = new XMLHttpRequest()
        try { x.open("GET", "file:///tmp/.ndg_tap/diag.mhev48", true); x.send() } catch (e) {}
    }
    function readMhev48() {
        if (!pg.hub) return
        pg.hub.readTo("/tmp/.ndg_mhev48.json", function(t) {
            if (!t || t === "") return
            var j = null; try { j = JSON.parse(t) } catch (e) { j = null }
            if (!j || j.ok !== 1 || j.kw === undefined) return
            pg.mhevOk = true
            pg.mhevKw = Number(j.kw)
            pg.mhevKwSmooth = pg._emaN(pg.mhevKwSmooth, pg.mhevKw, 0.45)
            if (j.a !== undefined) pg.mhevA = Number(j.a)
            if (j.v !== undefined) pg.mhevV = Number(j.v)
            if (j.soc !== undefined) pg.mhevSoc = Number(j.soc)
            if (j.temp !== undefined) pg.mhevTemp = Number(j.temp)
            if (pg.mhevKw < -0.75 && Math.abs(pg.mhevKw) > pg.mhevBoostPeakKw) pg.mhevBoostPeakKw = Math.abs(pg.mhevKw)
            if (pg.mhevKw > 0.25 && pg.mhevKw > pg.mhevRegenPeakKw) pg.mhevRegenPeakKw = pg.mhevKw
        })
    }
    Timer { interval: 2200; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.kickMhev48() }
    Timer { interval: 340; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.readMhev48() }
    property int clusterOil: 1
    property string clusterState: ""
    property string clusterSum: ""

    // Sensor-driven VGT turbo thermal soak model (0..100%) + automatic cool-down countdown when stopping hot
    property real turboHeat: 0
    property int coolDownSec: 0
    property int coolDoneTicks: 0

    function updateTurboHeat() {
        var r = isNaN(pg.rpm) ? 0 : pg.rpm
        var b = isNaN(pg.boostBar) ? 0 : pg.boostBar
        var o = isNaN(pg.oilC) ? 0 : pg.oilC
        var s = isNaN(pg.spd) ? 0 : pg.spd
        var ps = isNaN(pg.engPs) ? 0 : pg.engPs

        if (r < 400) {
            // Engine off: passive cooling
            pg.turboHeat = Math.max(0, pg.turboHeat - 1.2)
            pg.coolDownSec = 0
            return
        }
        // Heat input from boost, engine load/power, high RPM and hot oil (>100 °C)
        var delta = 0
        if (b >= 1.2) delta += 5.5
        else if (b >= 0.8) delta += 3.0
        else if (b >= 0.5) delta += 1.2
        if (ps >= 90) delta += 2.5
        else if (ps >= 60) delta += 1.0
        if (r >= 3000) delta += 1.8
        else if (r >= 2400) delta += 0.7
        if (o >= 108) delta += 2.0
        else if (o >= 102) delta += 0.8

        // Cooling from airflow + low exhaust load
        if (delta === 0) {
            if (s >= 40 && b < 0.30) delta = -2.8          // rolling with airflow cools fastest
            else if (s >= 5 && b < 0.35) delta = -1.8      // gentle city coasting
            else delta = -1.4                              // idling cool-down
        }
        pg.turboHeat = Math.max(0, Math.min(100, pg.turboHeat + delta))

        // Trigger / maintain cool-down timer when stopped with engine running (sensor-gated: never clears while still hot!)
        var stopped = (s < 2.0) && (r >= 400)
        if (stopped) {
            var stillHot = (pg.turboHeat >= 20) || (o >= 103)
            if (pg.coolDownSec > 0) {
                if (delta > 0) {
                    // Revving at standstill adds heat -> extend timer
                    pg.coolDownSec = Math.min(90, pg.coolDownSec + 5)
                } else if (pg.coolDownSec > 1) {
                    pg.coolDownSec = pg.coolDownSec - 1
                } else if (!stillHot) {
                    pg.coolDownSec = 0
                    pg.coolDoneTicks = 15
                }
                // If coolDownSec === 1 and stillHot, hold at 1 s ("wartet auf Abkühlung") until sensors drop below threshold
            } else if (pg.turboHeat >= 35 || o >= 104) {
                var sec = Math.round(pg.turboHeat * 0.9)
                if (o >= 108 && sec < 60) sec = 60
                else if (o >= 104 && sec < 35) sec = 35
                if (sec < 20) sec = 20
                if (sec > 90) sec = 90
                pg.coolDownSec = sec
                pg.coolDoneTicks = 0
            } else if (pg.coolDoneTicks > 0) {
                pg.coolDoneTicks = pg.coolDoneTicks - 1
            }
        } else {
            if (s >= 5.0) { pg.coolDownSec = 0; pg.coolDoneTicks = 0 }
        }
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: pg.updateTurboHeat() }

    function pickSetting(key, val) {
        if (key === "CLUSTER_OIL") pg.clusterOil = val
        if (!pg.hub) return
        pg.hub.hold(key, val)
        pg.hub.readTo("/tmp/.ndg_tap/aa/" + key + "_" + val, function(t) {
            if (t === "") { pg.hub.tapMsg = "choice file missing - re-plug the stick"; return }
            pg.hub.tap("core.settings-apply")
        })
    }
    property real tpFl: NaN
    property real tpFr: NaN
    property real tpRl: NaN
    property real tpRr: NaN
    property int tpUnit: 0
    property int tpWarn: 0

    // 100 ms fast feed from hub.f (ndg_fast.json) with EMA smoothing for calm, readable RPM / Boost / PS digits
    property var ff: hub ? hub.f : ({})
    function _emaN(cur, next, a) { return isNaN(cur) ? next : (cur + (next - cur) * a) }
    Timer {
        interval: 260; running: pg.visible; repeat: true
        onTriggered: {
            if (!isNaN(pg.rpmSmooth)) pg.rpmDisp = Math.round(pg.rpmSmooth / 10) * 10
            if (!isNaN(pg.boostSmooth)) pg.boostDisp = pg.boostSmooth
            if (!isNaN(pg.psSmooth)) pg.psDisp = pg.psSmooth
        }
    }
    onFfChanged: {
        if (!ff || ff.T === undefined) return
        if (ff.eok) {
            pg.latG = ff.lat / 9.80665
            pg.lonG = ff.lon / 9.80665
            var gtot = Math.sqrt(pg.latG * pg.latG + pg.lonG * pg.lonG)
            if (gtot > pg.peakG) pg.peakG = gtot
        }
        if (ff.sok) pg.steerDeg = ff.steer
        if (!isNaN(ff.spd) && ff.fs !== "none") pg.spd = ff.spd
        if (ff.ice && ff.ice.ok === 1) {
            pg.rpm = ff.ice.rpm
            pg.rpmSmooth = pg._emaN(pg.rpmSmooth, ff.ice.rpm, 0.22)
            if (isNaN(pg.rpmDisp)) pg.rpmDisp = Math.round(pg.rpmSmooth / 10) * 10
            if (pg.rpm > pg.rpmPeak) pg.rpmPeak = pg.rpm
            pg.thrPct = ff.ice.thr
            pg.brkBar = ff.ice.brk
            if (hub && hub.cOk("BOOST_BAR")) {
                pg.boostBar = ff.ice.bst
                pg.boostSmooth = pg._emaN(pg.boostSmooth, ff.ice.bst, 0.25)
                if (isNaN(pg.boostDisp)) pg.boostDisp = pg.boostSmooth
                if (pg.boostBar > pg.boostPeak) pg.boostPeak = pg.boostBar
            }
            if (ff.ice.nm > 0) pg.engNm = ff.ice.nm
            if (ff.ice.ps > 0) {
                pg.engPs = ff.ice.ps; pg.engKw = ff.ice.ps / 1.35962
                pg.psSmooth = pg._emaN(pg.psSmooth, ff.ice.ps, 0.25)
                if (isNaN(pg.psDisp)) pg.psDisp = pg.psSmooth
                if (pg.engPs > pg.psPeak) pg.psPeak = pg.engPs
            }
            if (ff.ice.gr > 0) pg.gearCur = ff.ice.gr
            if (ff.ice.gs >= 0) pg.gearSel = ff.ice.gs
        }
    }

    function warmTarget() { return 90 }
    function warmText(t) {
        if (isNaN(t)) return "WAITING FOR CAN"
        var tgt = pg.warmTarget()
        if (t < 60) return "COLD (< 60 °C) · GENTLE LOAD"
        if (t < tgt) return "WARMING UP (60–" + (tgt - 1) + " °C)"
        if (t <= 118) return "OPTIMAL (" + tgt + "–118 °C) · READY"
        return "HIGH TEMP (> 118 °C)"
    }
    function warmColor(t) {
        if (isNaN(t)) return "#6B7077"
        var tgt = pg.warmTarget()
        if (t < 60) return "#6AB4F0"
        if (t < tgt) return "#D9A441"
        if (t <= 118) return "#5BD17A"
        return "#F06A5B"
    }
    function gearText() {
        var s = ""
        if (pg.gearSel === 0) s = "P"
        else if (pg.gearSel === 7) s = "R"
        else if (pg.gearSel === 6) s = "N"
        else if (pg.gearSel === 5) s = "D"
        else if (pg.gearSel === 8) s = "S"
        if (pg.gearCur >= 1 && pg.gearCur <= 8) return (s === "D" || s === "S" || s === "") ? (s + pg.gearCur) : s
        return s !== "" ? s : "--"
    }
    function dmText(m) {
        if (m === 0) return "Normal"
        if (m === 1) return "Sport"
        if (m === 2) return "Eco"
        if (m === 8) return "Eco+"
        return "--"
    }
    function fmtTp(raw) {
        if (isNaN(raw)) return "--"
        // Hyundai TPMS11: unit 0=psi (1 psi/bit or 0.2 bar); most EU clusters send psi*1 or kPa/4; show bar if raw>60 else psi->bar
        if (pg.tpUnit === 1) return (raw * 0.025).toFixed(2) + " bar"
        if (pg.tpUnit === 2) return (raw * 0.1).toFixed(1) + " bar"
        // Default opendbc TPMS11 PRESSURE_xx = psi (e.g. 33..38 psi -> 2.28..2.62 bar)
        if (raw >= 18 && raw <= 65) return (raw * 0.0689476).toFixed(2) + " bar (" + Math.round(raw) + " psi)"
        return raw.toFixed(0)
    }

    property int histTick: 0
    function sample() {
        if (!hub) return
        var o = cVal("OIL_C")
        if (!isNaN(o)) { pg.oilC = o; pg.oilSrc = cSrc("OIL_C") }
        else {
            try {
                if (typeof AppNModeModel !== "undefined" && AppNModeModel && AppNModeModel.recentValueOilTemp !== undefined) {
                    var vo = Number(AppNModeModel.recentValueOilTemp)
                    if (!isNaN(vo) && vo > -39) { pg.oilC = vo; pg.oilSrc = "AppNModeModel" }
                }
            } catch (e) {}
        }
        if (!isNaN(pg.oilC) && (isNaN(pg.oilPeak) || pg.oilC > pg.oilPeak)) pg.oilPeak = pg.oilC

        var cl = cVal("COOL_C")
        if (!isNaN(cl)) { pg.coolC = cl; pg.coolSrc = cSrc("COOL_C") }
        pg.fuelC = cVal("FUEL_C")
        pg.atfC = cVal("ATF_C")
        var am = hub.num("AMB"); if (!isNaN(am)) pg.ambC = am

        var r = cVal("RPM"); if (!isNaN(r)) { pg.rpm = r; pg.rpmSmooth = pg._emaN(pg.rpmSmooth, r, 0.35); if (isNaN(pg.rpmDisp)) pg.rpmDisp = Math.round(r / 10) * 10; if (r > pg.rpmPeak) pg.rpmPeak = r }
        var b = cVal("BOOST_BAR"); if (!isNaN(b)) { pg.boostBar = b; pg.boostSmooth = pg._emaN(pg.boostSmooth, b, 0.35); if (isNaN(pg.boostDisp)) pg.boostDisp = b; pg.boostSrc = cSrc("BOOST_BAR") } else { pg.boostBar = NaN; pg.boostSmooth = NaN; pg.boostDisp = NaN; pg.boostSrc = "" }
        var bm = cVal("BOOST_MAX"); if (!isNaN(bm) && bm > pg.boostPeak) pg.boostPeak = bm
        var tq = cVal("TQI_PCT"); if (!isNaN(tq)) pg.tqiPct = tq
        var nm = cVal("ENG_NM"); if (!isNaN(nm)) pg.engNm = nm
        var kw = cVal("ENG_KW"); if (!isNaN(kw)) pg.engKw = kw
        var ps = cVal("ENG_PS"); if (!isNaN(ps)) { pg.engPs = ps; if (ps > pg.psPeak) pg.psPeak = ps }
        var th = cVal("THR_PCT"); if (!isNaN(th)) pg.thrPct = th
        var br = cVal("BRK_BAR"); if (!isNaN(br)) pg.brkBar = br
        var gc = cVal("GEAR_CUR"); if (!isNaN(gc)) pg.gearCur = Math.round(gc)
        var gs = cVal("GEAR_SEL"); if (!isNaN(gs)) pg.gearSel = Math.round(gs)

        var sp = hub.num("SPD"); if (!isNaN(sp)) pg.spd = sp
        var dp = cVal("DPF_STAT"); if (!isNaN(dp)) pg.dpfStat = Math.round(dp)
        var gl = cVal("GLOW_STAT"); if (!isNaN(gl)) pg.glowStat = Math.round(gl)
        var im = cVal("INJ_MG")
        if (!isNaN(im)) {
            pg.injMg = im
            if (!isNaN(pg.rpm) && pg.rpm > 100) {
                pg.injLh = (pg.injMg * 2.0 * pg.rpm * 60.0) / 835000.0
                pg.injL100 = (!isNaN(pg.spd) && pg.spd >= 10) ? Math.min(99.9, pg.injLh / pg.spd * 100.0) : NaN
            } else {
                pg.injLh = 0; pg.injL100 = NaN
            }
        }
        var rb = cVal("RAIL_BAR"); if (!isNaN(rb)) { pg.railBar = rb; if (rb > pg.railPeak) pg.railPeak = rb }
        var rt = cVal("RAIL_TGT"); if (!isNaN(rt)) pg.railTgt = rt
        pg.ibsA = cVal("IBS_A")
        pg.ibsW = cVal("IBS_W")
        pg.vb12 = cVal("VB_12V")
        pg.altDuty = cVal("ALT_DUTY")
        var v12 = cVal("V12SOC"); if (!isNaN(v12)) pg.v12Soc = v12
        var gd = cVal("GAS_DTE"); if (isNaN(gd)) gd = cVal("DTE1"); if (!isNaN(gd)) pg.gasDte = gd
        var od = hub.num("ODO"); if (isNaN(od)) od = cVal("ODO1"); if (!isNaN(od) && od > 0) pg.odoKm = od
        var dm = cVal("DRIVE_MODE"); if (!isNaN(dm)) pg.driveMode = Math.round(dm)

        if (pg.histTick % 2 === 0 && hub) {
            hub.readTo("/tmp/.ndg_settings.conf", function(t) {
                if (t !== "") {
                    var v = hub.heldNum(t, "CLUSTER_OIL"); if (v >= 0) pg.clusterOil = v
                }
            })
            hub.readTo("/tmp/.ndg_cantx.json", function(t) {
                var j = null; try { j = JSON.parse(t) } catch (e) { j = null }
                if (j && j.mode === "nav-follow") { pg.clusterState = String(j.fstate || ""); pg.clusterSum = String(j.follow || "") }
            })
        }

        pg.tpFl = cVal("TPMS_FL"); pg.tpFr = cVal("TPMS_FR"); pg.tpRl = cVal("TPMS_RL"); pg.tpRr = cVal("TPMS_RR")
        var tu = cVal("TPMS_UNIT"); if (!isNaN(tu)) pg.tpUnit = Math.round(tu)
        var tw = cVal("TPMS_WARN"); if (!isNaN(tw)) pg.tpWarn = Math.round(tw)

        // Append oil temperature history every 3 s (80 samples = 4 min warm-up curve)
        pg.histTick = (pg.histTick + 1) % 6
        if (pg.histTick === 1 && !isNaN(pg.oilC)) {
            var a = pg.oilHist.slice(pg.oilHist.length >= 80 ? pg.oilHist.length - 79 : 0)
            a.push(Math.round(pg.oilC * 10) / 10)
            pg.oilHist = a
        }
    }
    Timer { interval: 500; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.sample() }

    property real gap: 12
    property real availW: Math.max(960, pg.width - 4)
    property real col1W: Math.floor((availW - 2 * gap) * 0.34)
    property real col2W: Math.floor((availW - 2 * gap) * 0.32)
    property real col3W: availW - col1W - col2W - 2 * gap
    property real col2X: col1W + gap
    property real col3X: col1W + col2W + 2 * gap

    property bool isDbgLayout: !!(hub && hub.debug)
    property int row1Y: 38
    property int row1H: isDbgLayout ? 286 : 264
    property int row2Y: row1Y + row1H + 8
    property int row2H: isDbgLayout ? 314 : 272

    Flickable {
        id: fl; x: 0; y: 0; width: pg.width; height: pg.height - 26
        contentWidth: pg.width; contentHeight: pg.row2Y + pg.row2H + 4; clip: true
        interactive: contentHeight > height
        flickableDirection: Flickable.VerticalFlick; boundsBehavior: Flickable.StopAtBounds

        Text { id: ttl; x: 0; y: 0; text: "Engine · Oil Temp"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 30 }
        Text { x: ttl.width + 18; y: 9; width: pg.availW - ttl.width - 24; elide: Text.ElideRight
               text: pg.lbl("1.6 CRDi · live M-CAN + C-CAN")
               color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 18 }

        // ==================== ROW 1: OIL TEMP (HERO) | RPM / BOOST & GEAR | TEMPERATURES ====================
        NdgCard {
            id: oilCard; x: 0; y: pg.row1Y; width: pg.col1W; height: pg.row1H; title: "Engine oil temperature"
            note: pg.oilSrc !== "" ? pg.oilSrc : "0x492 / 0x15E"
            accent: pg.clusterState === "oil"

            NdgBigValue {
                x: 0; y: -6; size: 78
                value: isNaN(pg.oilC) ? "--" : pg.oilC.toFixed(1)
                unit: "°C"
                src: isNaN(pg.oilPeak) ? "" : ("peak " + pg.oilPeak.toFixed(1) + " °C")
                sub: ""
            }
            Rectangle {
                x: parent.width - 216; y: 2; width: 214; height: 32; radius: 16
                color: "#16181D"; border.color: pg.warmColor(pg.oilC); border.width: 2
                Text { anchors.centerIn: parent; color: pg.warmColor(pg.oilC); font.family: "HKMC_FONT_B"; font.pixelSize: 12
                       text: pg.warmText(pg.oilC) }
            }
            // Sleek thermal oil bar (0..150 °C) with zone markers at 60 °C, target (90 °C) and 120 °C
            Item {
                x: 0; y: 94; width: parent.width; height: 34
                property real frac: isNaN(pg.oilC) ? 0 : Math.max(0, Math.min(1, pg.oilC / 150.0))
                Rectangle {
                    id: oilTrack; x: 0; y: 0; width: parent.width; height: 14; radius: 7
                    color: "#1B1E24"; border.color: "#2C3038"; border.width: 1
                    // Subtle zone tints
                    Rectangle { x: 1; y: 1; width: Math.max(0, parent.width * 0.40 - 1); height: 12; radius: 6; color: "#1F354C"; opacity: 0.45 }
                    Rectangle { x: parent.width * 0.40; y: 1; width: parent.width * (pg.warmTarget() / 150.0 - 0.40); height: 12; color: "#4A3A18"; opacity: 0.40 }
                    Rectangle { x: parent.width * (pg.warmTarget() / 150.0); y: 1; width: parent.width * (0.80 - pg.warmTarget() / 150.0); height: 12; color: "#1A3D26"; opacity: 0.45 }
                    Rectangle { x: parent.width * 0.80; y: 1; width: Math.max(0, parent.width * 0.20 - 1); height: 12; radius: 6; color: "#4A1E1A"; opacity: 0.45 }
                    // Active fill
                    Rectangle {
                        x: 1; y: 1; height: 12; radius: 6
                        width: Math.max(0, Math.min(parent.width - 2, (parent.width - 2) * parent.parent.frac))
                        color: pg.warmColor(pg.oilC)
                    }
                    // Target tick marker (e.g. 90 °C)
                    Rectangle { x: Math.round(parent.width * (pg.warmTarget() / 150.0)) - 1; y: -2; width: 2; height: 18; radius: 1; color: "#F4F5F6" }
                }
                Text { x: 0; y: 17; color: "#6B7077"; font.family: "HKMC_FONT_R"; font.pixelSize: 12; text: "0°" }
                Text { x: parent.width * 0.40 - 10; y: 17; color: "#6AB4F0"; font.family: "HKMC_FONT_R"; font.pixelSize: 12; text: "60°" }
                Text { x: parent.width * (pg.warmTarget() / 150.0) - 12; y: 17; color: "#5BD17A"; font.family: "HKMC_FONT_B"; font.pixelSize: 12; text: pg.warmTarget() + "°" }
                Text { x: parent.width * 0.80 - 14; y: 17; color: "#F06A5B"; font.family: "HKMC_FONT_R"; font.pixelSize: 12; text: "120°" }
                Text { anchors.right: parent.right; y: 17; color: "#6B7077"; font.family: "HKMC_FONT_R"; font.pixelSize: 12; text: "150°" }
            }
            NdgSpark {
                x: 0; y: 132; width: parent.width; height: 32
                values: pg.oilHist; line: pg.warmColor(pg.oilC)
            }
            Row {
                x: 0; y: 170; spacing: 8; height: 36
                Text { anchors.verticalCenter: parent.verticalCenter; color: pg.clusterState === "oil" ? "#5BD17A" : "#C9CDD2"
                       font.family: "HKMC_FONT_B"; font.pixelSize: 15
                       text: pg.clusterState === "oil" ? "Tacho LIVE:" : "Tacho (Navi):" }
                Repeater {
                    model: [ { v: 0, l: "Off" }, { v: 1, l: "°C + Bar" }, { v: 2, l: "No Bar" } ]
                    delegate: Rectangle {
                        width: 96; height: 34; radius: 10
                        color: pg.clusterOil === modelData.v ? "#2E7D3E" : "#23262D"
                        border.color: pg.clusterOil === modelData.v ? "#5BD17A" : "#3A3E47"; border.width: 1
                        Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 15; text: modelData.l }
                        MouseArea { anchors.fill: parent; onClicked: pg.pickSetting("CLUSTER_OIL", modelData.v) }
                    }
                }
            }
        }

        NdgCard {
            id: boostCard; x: pg.col2X; y: pg.row1Y; width: pg.col2W; height: pg.row1H
            title: pg.hasBoost ? "Turbo boost · RPM" : "Engine RPM · Gear"
            note: pg.hasBoost ? pg.boostSrc : "EMS11 / TCU"

            NdgGauge {
                x: 0; y: -8; width: 226; height: 212
                min: pg.hasBoost ? -0.5 : 0
                max: pg.hasBoost ? 2.0 : ((!isNaN(pg.rpm) && pg.rpm > 4800) ? 7000 : 5000)
                unit: pg.hasBoost ? "bar" : "rpm"
                value: pg.hasBoost ? (isNaN(pg.boostDisp) ? pg.boostBar : pg.boostDisp) : (isNaN(pg.rpmSmooth) ? 0 : pg.rpmSmooth)
                valueText: pg.hasBoost ? "" : (isNaN(pg.rpmDisp) ? "--" : Math.round(pg.rpmDisp).toString())
                foot: pg.hasBoost ? ("peak " + pg.boostPeak.toFixed(2) + " bar") : ("peak " + Math.round(pg.rpmPeak) + " rpm")
                src: ""
            }
            Column {
                x: 238; y: 4; width: parent.width - 242; spacing: 8
                Rectangle {
                    width: 84; height: 50; radius: 12; color: "#1B222C"; border.color: "#4B8BF0"; border.width: 2
                    Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 28; text: pg.gearText() }
                }
                Text { color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 32
                       text: pg.hasBoost ? (isNaN(pg.rpmDisp) ? "-- rpm" : (Math.round(pg.rpmDisp) + " rpm"))
                                         : (isNaN(pg.engNm) ? "-- Nm" : (Math.round(pg.engNm) + " Nm")) }
                NdgBarMeter {
                    width: parent.width
                    value: isNaN(pg.rpmSmooth) ? pg.rpm : pg.rpmSmooth
                    max: (!isNaN(pg.rpm) && pg.rpm > 4800) ? 7000 : 5000
                    target: (!isNaN(pg.rpm) && pg.rpm > 4800) ? 6500 : 4500
                    fill: (!isNaN(pg.rpm) && pg.rpm > 4200) ? "#F06A5B" : "#5BD17A"
                }
                Text { color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
                       text: "Drive mode: " + pg.dmText(pg.driveMode) }
            }
        }

        NdgCard {
            x: pg.col3X; y: pg.row1Y; width: pg.col3W; height: pg.row1H; title: "Temperatures"
            accent: pg.coolDownSec > 0
            Column {
                x: 0; y: 0; width: parent.width; spacing: 3
                NdgRow { label: "Coolant"; value: pg.f1(pg.coolC, 1) + " °C"; src: pg.coolSrc }
                NdgBarMeter { width: parent.width; value: pg.coolC; max: 130; target: 90; fill: pg.warmColor(pg.coolC) }
                NdgRow { label: "Diesel fuel"; value: pg.f1(pg.fuelC, 1) + " °C"; src: "CAN1 0x545" }
                NdgBarMeter { width: parent.width; value: pg.fuelC; max: 80; fill: "#6AB4F0" }
                NdgRow { label: "Ambient"; value: pg.f1(pg.ambC, 0) + " °C"; src: "CAN0 0x1DF" }
                NdgRow {
                    label: pg.coolDownSec > 0 ? "Kaltfahren" : "Turbo-Last"
                    value: pg.coolDownSec > 1
                           ? (pg.coolDownSec + " s (" + Math.round(pg.turboHeat) + "%)")
                           : (pg.coolDownSec === 1
                              ? ("HEISS (" + Math.round(pg.turboHeat) + "%)")
                              : (pg.coolDoneTicks > 0
                                 ? "KÜHL · STOP OK"
                                 : (Math.round(pg.turboHeat) + "% · " + (pg.turboHeat >= 35 ? "heiß" : "OK"))))
                    src: ""
                }
                NdgBarMeter {
                    width: parent.width; value: pg.turboHeat; max: 100; target: 35
                    fill: pg.coolDownSec > 0 ? "#F09B4B" : (pg.turboHeat >= 65 ? "#F06A5B" : (pg.turboHeat >= 35 ? "#D9A441" : "#5BD17A"))
                }
            }
        }

        // ==================== ROW 2: POWER/TORQUE/PEDALS | SPEED & G-FORCE | CRDi / 12V ====================
        NdgCard {
            x: 0; y: pg.row2Y; width: pg.col1W; height: pg.row2H; title: "Power · torque · pedals"
            Column {
                x: 0; y: 0; width: parent.width; spacing: 4
                Row {
                    spacing: 24
                    Column {
                        Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: "ENGINE POWER" }
                        Text { color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 30
                               text: isNaN(pg.psDisp) ? (isNaN(pg.engPs) ? "-- PS" : (Math.round(pg.engPs) + " PS (" + Math.round(pg.engKw) + " kW)"))
                                                      : (Math.round(pg.psDisp) + " PS (" + Math.round(pg.psDisp / 1.35962) + " kW)") }
                        Text { color: pg.isMhsgBoost() ? "#4FC3F7" : "#6B7077"; font.family: pg.isMhsgBoost() ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 14
                               text: pg.isMhsgBoost()
                                     ? ("48V +" + (Math.abs(pg.mhevKwSmooth) * 1.35962).toFixed(1) + " PS · peak " + Math.round(pg.psPeak) + " PS")
                                     : ("session peak " + Math.round(pg.psPeak) + " PS") }
                    }
                    Column {
                        Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: "NET TORQUE" }
                        Text { color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 30
                               text: isNaN(pg.engNm) ? "-- Nm" : (Math.round(pg.engNm) + " Nm") }
                        Text { color: "#6B7077"; font.family: "HKMC_FONT_R"; font.pixelSize: 14
                               text: "TQI " + pg.f1(pg.tqiPct, 0) + " %" }
                    }
                }
                NdgRow { label: "Throttle pedal"; value: pg.f1(pg.thrPct, 0) + " %"; src: "CAN1 0x329" }
                NdgBarMeter { width: parent.width; value: pg.thrPct; max: 100; fill: "#5BD17A" }
                NdgRow { label: "Brake pressure"; value: pg.f1(pg.brkBar, 1) + " bar"; src: "CAN1 0x220" }
                NdgBarMeter { width: parent.width; value: pg.brkBar; max: 120; fill: "#F06A5B" }
            }
        }

        NdgCard {
            x: pg.col2X; y: pg.row2Y; width: pg.col2W; height: pg.row2H; title: "Speed · G-Force"
            Column {
                x: 0; y: 0; width: parent.width; spacing: 4
                NdgRow { label: "Speed"; value: pg.f1(pg.spd, 0) + " km/h"; src: "0x4F1 / 0x56E" }
                NdgRow { label: "Lateral G"; value: pg.f1(pg.latG, 2) + " g"; src: "CAN1 0x220" }
                NdgRow { label: "Longitudinal G"; value: pg.f1(pg.lonG, 2) + " g"; src: "peak " + pg.peakG.toFixed(2) + " g" }
                NdgRow { label: "Steering angle"; value: isNaN(pg.steerDeg) ? "--" : (pg.steerDeg.toFixed(0) + "°"); src: "CAN1 0x2B0" }
                NdgRow { label: "Fuel range"; value: pg.f1(pg.gasDte, 0) + " km" + (isNaN(pg.odoKm) ? "" : (" · " + Math.round(pg.odoKm) + " km")); src: "0x50C / 0x56E" }
            }
        }

        NdgCard {
            x: pg.col3X; y: pg.row2Y; width: pg.col3W; height: pg.row2H
            title: "48 V MHSG · CRDi · 12 V"
            note: (pg.mhevOk && !isNaN(pg.mhevSoc))
                  ? ("48V " + Math.round(pg.mhevSoc) + "%"
                     + ((pg.mhevBoostPeakKw > 0 || pg.mhevRegenPeakKw > 0)
                        ? (" · -" + pg.mhevBoostPeakKw.toFixed(1) + "/+" + pg.mhevRegenPeakKw.toFixed(1) + " kW")
                        : ""))
                  : "0x7E4 / C-CAN"
            accent: pg.isMhsgBoost() || pg.isMhsgRegen()
            Column {
                x: 0; y: 0; width: parent.width; spacing: 3
                NdgRow {
                    label: "48 V Startergen."
                    vsize: 22
                    value: pg.mhsgText()
                    valueColor: pg.mhsgColor()
                    src: "0x7E4"
                }
                // Bidirectional center-zero 48V MHSG bar: Left = E-Boost (-12..0 kW), Right = Recuperation (0..+12 kW)
                Item {
                    width: parent.width; height: 12
                    property real kwClamped: (!pg.mhevOk || isNaN(pg.mhevKwSmooth)) ? 0 : Math.max(-12.0, Math.min(12.0, pg.mhevKwSmooth))
                    property real boostFrac: kwClamped < 0 ? (Math.abs(kwClamped) / 12.0) : 0
                    property real regenFrac: kwClamped > 0 ? (kwClamped / 12.0) : 0
                    Rectangle {
                        anchors.fill: parent; radius: 6
                        color: "#181B22"; border.color: "#2C303A"; border.width: 1
                        // Left fill: E-Boost (grows leftward from center)
                        Rectangle {
                            property real halfW: (parent.width - 4) * 0.5
                            width: Math.round(halfW * parent.parent.boostFrac)
                            x: Math.round(parent.width * 0.5) - width
                            y: 1; height: parent.height - 2; radius: 5
                            color: pg.isMhsgBoost() ? "#4FC3F7" : "#6C7A89"
                            visible: width > 1
                        }
                        // Right fill: Recuperation (grows rightward from center)
                        Rectangle {
                            property real halfW: (parent.width - 4) * 0.5
                            x: Math.round(parent.width * 0.5)
                            width: Math.round(halfW * parent.parent.regenFrac)
                            y: 1; height: parent.height - 2; radius: 5
                            color: "#5BD17A"
                            visible: width > 1
                        }
                        // Center zero tick
                        Rectangle {
                            x: Math.round(parent.width * 0.5) - 1; y: -1
                            width: 2; height: parent.height + 2; radius: 1; color: "#D7DADD"
                        }
                    }
                }
                NdgRow {
                    label: "DPF · Glühen"
                    vsize: 22
                    value: (pg.dpfStat < 0 ? "--" : (pg.dpfStat === 0 ? "OK" : (pg.dpfStat === 1 ? "REGEN" : "CHECK")))
                           + " · " + (pg.glowStat < 0 ? "--" : (pg.glowStat === 1 ? "Vorglühen" : "Aus"))
                    valueColor: (pg.dpfStat > 0 || pg.glowStat === 1) ? "#D9A441" : "#F0F1F2"
                    src: "0x492 / 0x260"
                }
                NdgRow {
                    label: "Common-Rail"
                    vsize: 22
                    value: isNaN(pg.railBar) ? "--"
                           : (Math.round(pg.railBar) + " bar" + (!isNaN(pg.railTgt) ? (" (Soll " + Math.round(pg.railTgt) + ")") : ""))
                    src: "0x5CF"
                }
                NdgRow {
                    label: "Einspritzung"
                    vsize: 22
                    value: isNaN(pg.injMg) ? "--"
                           : (pg.injMg <= 0.1
                              ? "0.0 mg · Schub"
                              : (pg.injMg.toFixed(1) + " mg · " + (!isNaN(pg.injL100) ? (pg.injL100.toFixed(1) + " L/100") : (pg.injLh.toFixed(1) + " L/h"))))
                    src: "0x260"
                }
                NdgRow {
                    label: "12 V Bordnetz"
                    vsize: 21
                    value: pg.f1(pg.vb12, 2) + " V"
                           + (isNaN(pg.ibsA) ? "" : (" · " + (pg.ibsA >= 0 ? "+" : "") + pg.ibsA.toFixed(1) + " A"))
                           + (isNaN(pg.ibsW) ? "" : (" (" + (pg.ibsW >= 0 ? "+" : "") + Math.round(pg.ibsW) + " W)"))
                    valueColor: isNaN(pg.ibsA) ? "#F0F1F2" : (pg.ibsA >= 0 ? "#5BD17A" : "#D9A441")
                    src: "0x549"
                }
            }
        }
    }
    NdgScrollHint { flick: fl }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
