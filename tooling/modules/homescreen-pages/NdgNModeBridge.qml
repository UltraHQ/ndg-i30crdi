// Live 1.6 CRDi C-CAN -> Hyundai Factory N-Mode bridge + 2024 Facelift Track/Racing UI toggle.
// Runs persistently inside AppHomeScreen's main.qml (RAM-only bind-mount).
// Feeds real C-CAN telemetry (/tmp/.ndg_fast.json + /tmp/.ndg_can.json) directly into AppNModeModel's
// native Q_SLOTS so Hyundai's original N-Mode gauges, dual-gauges, live graphs, and gear/RPM display
// work with live CRDi turbo boost, torque, power, oil temp, coolant, throttle, brake pressure, and 7-DCT gear.
import QtQuick 2.3

Item {
    id: br
    width: 0; height: 0; visible: false

    property var adminOverlay: null
    property var liveStore: null
    property string lastKeyCmd: ""
    property int trackUi: 0
    property int crdiFeed: 1
    property bool inited: false
    property bool hasBoost: false
    property real lastFastT: -1
    property real prevSpdT: -1
    property double prevSpdMs: 0.0
    property real lastSlowT: -1
    property int gTick: 1
    property double latZero: 0.0
    property double lonZero: 0.0
    property bool zeroInit: false
    property double emaLatG: 0.0
    property double emaLonG: 0.0
    property double emaBoostBar: 0.0
    property double emaPs: 0.0
    property double emaNm: 0.0

    function hasModel() {
        try { return typeof AppNModeModel !== "undefined" && AppNModeModel !== null } catch (e) { return false }
    }
    function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

    function applyTrackUi() {
        if (!hasModel()) return
        try {
            var want = (br.trackUi === 1)
            if (AppNModeModel.nModeTrackUI !== want) AppNModeModel.nModeTrackUI = want
        } catch (e) {}
    }

    function ensureInit() {
        if (br.inited || !hasModel()) return
        try {
            // 1 atm reference (28 * 10.7316 + 458.98 = 759.46 mmHg -> * 1.333 = 1012.37 hPa)
            AppNModeModel.slotAMP_CAN(28)
            // Torque scale = 400 Nm (MUL_CODE=3 enables TQ_STND update; 40 * 10 = 400 Nm; zero friction offset)
            AppNModeModel.slotMUL_CODE(3)
            AppNModeModel.slotTQ_STND(40)
            AppNModeModel.slotTQFR(0)
            // Make 7-DCT gear indicator visible on Speed/Gear/RPM screen (CANConfTcu !== -1)
            if (AppNModeModel.CANConfTcu === -1) AppNModeModel.slotCONF_TCU(1)
            br.inited = true
        } catch (e) {}
    }

    function readText(path, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE) return
            cb(x.responseText || "")
        }
        try { x.open("GET", "file://" + path, true); x.send() } catch (e) {}
    }

    function parseConfInt(txt, key, defVal) {
        var re = new RegExp("(^|\\n)" + key + "=([^\\r\\n]+)")
        var m = re.exec(txt)
        if (!m) return defVal
        var n = parseInt(m[2], 10)
        return isNaN(n) ? defVal : n
    }

    // Poll /tmp/.ndg_key_cmd every 200 ms for physical MEDIA -> Admin & NAV -> N-Mode triggers
    Timer {
        interval: 200; running: true; repeat: true; triggeredOnStart: false
        onTriggered: {
            br.readText("/tmp/.ndg_key_cmd", function(t) {
                var s = (t || "").replace(/^\s+|\s+$/g, "")
                if (!s || s === br.lastKeyCmd) return
                br.lastKeyCmd = s
                if (s.indexOf("admin ") === 0) {
                    if (br.adminOverlay) {
                        var open = !br.adminOverlay.active
                        if (open) {
                            try {
                                if (typeof QML_Handler !== "undefined" && typeof HMIEVENTS !== "undefined" && HMIEVENTS.EVT_GOTO_HOME_ADVANCED_SCREEN !== undefined)
                                    QML_Handler.qmlSendEvtKey(HMIEVENTS.EVT_GOTO_HOME_ADVANCED_SCREEN)
                            } catch (e) {}
                        }
                        br.adminOverlay.active = open
                    }
                } else if (s.indexOf("nmode ") === 0) {
                    if (br.adminOverlay) br.adminOverlay.active = false
                    try {
                        if (typeof QML_Handler !== "undefined" && typeof HMIEVENTS !== "undefined" && HMIEVENTS.EVT_GOTO_N_MODE !== undefined)
                            QML_Handler.qmlChangeTopMsg(HMIEVENTS.EVT_GOTO_N_MODE)
                    } catch (e) {}
                } else if (s.indexOf("close ") === 0) {
                    if (br.adminOverlay) br.adminOverlay.active = false
                }
            })
        }
    }

    // Poll /tmp/.ndg_settings.conf every 2 s for NMODE_TRACK_UI and NMODE_CRDI_FEED
    Timer {
        interval: 2000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            br.readText("/tmp/.ndg_settings.conf", function(t) {
                if (!t) return
                br.trackUi = br.parseConfInt(t, "NMODE_TRACK_UI", 0)
                br.crdiFeed = br.parseConfInt(t, "NMODE_CRDI_FEED", 1)
                if (br.liveStore && br.crdiFeed !== 1) br.liveStore.active = false
                br.applyTrackUi()
            })
        }
    }

    // Poll /tmp/.ndg_can.json every 1 s for slow temps (Oil Temp, Coolant) + Boost validity
    Timer {
        interval: 1000; running: br.crdiFeed === 1; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (!br.hasModel()) return
            br.applyTrackUi()
            br.ensureInit()
            br.readText("/tmp/.ndg_can.json", function(t) {
                if (!t) return
                var c = null; try { c = JSON.parse(t) } catch (e) { return }
                if (!c || c.T === undefined || c.T === br.lastSlowT) return
                br.lastSlowT = c.T
                br.hasBoost = (c.BOOST_BAR_OK === 1)
                try {
                    if (c.OIL_C_OK === 1 && !isNaN(c.OIL_C)) {
                        // calculationOilTemp: raw * 0.75 - 40
                        var oRaw = br.clamp(Math.round((Number(c.OIL_C) + 40.0) / 0.75), 0, 254)
                        AppNModeModel.slotCR_Ems_EngOilTemp(oRaw)
                    }
                    if (c.COOL_C_OK === 1 && !isNaN(c.COOL_C)) {
                        // calculationCoolantTemp: raw * 0.75 - 48
                        var cRaw = br.clamp(Math.round((Number(c.COOL_C) + 48.0) / 0.75), 0, 254)
                        AppNModeModel.slotTEMP_ENG(cRaw)
                    }
                    if (c.AMB_OK === 1 && !isNaN(c.AMB)) {
                        AppNModeModel.slotAmbientTempC(Math.round(Number(c.AMB)))
                    }
                } catch (e) {}
            })
        }
    }

    // Poll /tmp/.ndg_fast.json every 150 ms (~6.7 Hz) for live RPM, Turbo Boost, Torque, Power, Throttle, Brake, Speed, 7-DCT Gear, G-Force
    Timer {
        interval: 150; running: br.crdiFeed === 1; repeat: true; triggeredOnStart: false
        onTriggered: {
            if (!br.hasModel()) return
            br.ensureInit()
            br.readText("/tmp/.ndg_fast.json", function(t) {
                if (!t) return
                var f = null; try { f = JSON.parse(t) } catch (e) { return }
                if (!f || f.T === undefined || f.T === br.lastFastT) return
                br.lastFastT = f.T
                try {
                    var spd = (f.fs !== "none" && !isNaN(f.spd)) ? Math.max(0.0, Number(f.spd)) : 0.0
                    if (br.liveStore) {
                        br.liveStore.spdKmh = spd
                        br.liveStore.active = true
                    }
                    if (f.fs !== "none" && !isNaN(f.spd)) {
                        AppNModeModel.slotCANSpeedValue(spd)
                        AppNModeModel.calculationSpeed()
                    }
                    var spdMs = spd / 3.6
                    var dtS = (br.prevSpdT > 0 && f.T > br.prevSpdT) ? ((Number(f.T) - br.prevSpdT) / 1000.0) : 0.0
                    var kinLonG = (dtS >= 0.04 && dtS <= 1.2) ? br.clamp(((spdMs - br.prevSpdMs) / dtS) / 9.80665, -1.5, 1.5) : 0.0
                    br.prevSpdT = Number(f.T)
                    br.prevSpdMs = spdMs
                    var steerDeg = (f.sok === 1 && !isNaN(f.steer)) ? Number(f.steer) : 0.0
                    var kinLatG = (spd >= 3.0 && f.sok === 1)
                                  ? br.clamp(((spdMs * spdMs) / 2.65) * Math.tan((steerDeg * Math.PI / 180.0) / 13.4) / 9.80665, -1.5, 1.5)
                                  : 0.0
                    var hasEspG = (f.eok === 1 && !isNaN(f.lat) && !isNaN(f.lon))
                    if (hasEspG || f.fs !== "none") {
                        // ESP12 (can1:0x220) reports m/s^2 at 100 Hz; kinematic fallback if ESP12 is absent.
                        // Auto-zero static mounting/slope bias while standing still (< 2.5 km/h).
                        var rawLatG = hasEspG ? br.clamp(Number(f.lat) / 9.80665, -2.0, 2.0) : kinLatG
                        var rawLonG = hasEspG ? br.clamp(Number(f.lon) / 9.80665, -2.0, 2.0) : kinLonG
                        if (spd < 2.5) {
                            if (hasEspG) {
                                if (!br.zeroInit) {
                                    br.latZero = br.clamp(rawLatG, -0.30, 0.30)
                                    br.lonZero = br.clamp(rawLonG, -0.30, 0.30)
                                    br.zeroInit = true
                                } else {
                                    br.latZero = br.clamp(br.latZero * 0.92 + rawLatG * 0.08, -0.30, 0.30)
                                    br.lonZero = br.clamp(br.lonZero * 0.92 + rawLonG * 0.08, -0.30, 0.30)
                                }
                            }
                            br.emaLatG = 0.0
                            br.emaLonG = 0.0
                        } else {
                            var adjLat = hasEspG ? br.clamp(rawLatG - br.latZero, -2.0, 2.0) : rawLatG
                            var adjLon = hasEspG ? br.clamp(rawLonG - br.lonZero, -2.0, 2.0) : rawLonG
                            br.emaLatG = br.emaLatG * 0.65 + adjLat * 0.35
                            br.emaLonG = br.emaLonG * 0.65 + adjLon * 0.35
                        }
                        var latG = (Math.abs(br.emaLatG) < 0.02) ? 0.0 : br.emaLatG
                        var lonG = (Math.abs(br.emaLonG) < 0.02) ? 0.0 : br.emaLonG
                        var gx = Math.round(latG * 111.0)
                        var gy = Math.round(lonG * 111.0)
                        var gr2 = Math.sqrt(gx * gx + gy * gy)
                        if (gr2 > 222) { gx = Math.round(gx * 222.0 / gr2); gy = Math.round(gy * 222.0 / gr2) }
                        var pt = Qt.point(gx, gy)
                        br.gTick = (br.gTick >= 1000000) ? 1 : (br.gTick + 1)
                        if (br.liveStore) {
                            br.liveStore.latG = latG
                            br.liveStore.lonG = lonG
                            br.liveStore.gPt = pt
                            br.liveStore.gTick = br.gTick
                            br.liveStore.active = true
                        }
                        if (AppNModeModel.currentIndexGForce === 0) AppNModeModel.currentIndexGForce = 1
                    }
                    if (f.ice && !isNaN(f.ice.brk) && (f.eok === 1 || f.ice.ok === 1)) {
                        // calculationBrakePress: bar = raw * 0.1
                        var brkRaw = br.clamp(Math.round(br.clamp(Number(f.ice.brk), 0.0, 200.0) * 10.0), 0, 8190)
                        AppNModeModel.slotCylPres(brkRaw)
                    }
                    if (f.ice && f.ice.ok === 1) {
                        var rpm = Number(f.ice.rpm)
                        var thr = !isNaN(f.ice.thr) ? br.clamp(Number(f.ice.thr), 0.0, 100.0) : 0.0
                        var idling = (spd < 2.5 && thr < 1.5)
                        var footOff = (thr < 0.8)
                        if (!isNaN(rpm) && rpm >= 0) {
                            // slotN: rpm = raw * 0.25
                            AppNModeModel.slotN(br.clamp(Math.round(rpm * 4.0), 0, 65535))
                        }
                        if (br.hasBoost && !isNaN(f.ice.bst)) {
                            // EMA-smoothed boost with idle/foot-off decay -> zero 0/1/2 PSI flicker
                            var rawBst = (idling || (footOff && Number(f.ice.bst) < 0.08)) ? 0.0 : Math.max(0.0, Number(f.ice.bst))
                            br.emaBoostBar = br.emaBoostBar * 0.70 + rawBst * 0.30
                            var bstBar = (idling || br.emaBoostBar < 0.045) ? 0.0 : br.emaBoostBar
                            if (br.liveStore) {
                                br.liveStore.turboKpa = bstBar * 100.0
                                br.liveStore.active = true
                            }
                            var bstRaw = br.clamp(Math.round((1012.3666 + bstBar * 1000.0) / 1.322), 0, 3097)
                            AppNModeModel.slotCR_Ems_BstPre(bstRaw)
                        }
                        if (!isNaN(f.ice.nm)) {
                            // EMA-smoothed torque & power with idle/overrun zeroing -> zero 0/1/2 PS flicker
                            var rawNm = (idling || footOff) ? 0.0 : br.clamp(Number(f.ice.nm), 0.0, 400.0)
                            var rawPs = (idling || footOff) ? 0.0 : (!isNaN(f.ice.ps) ? br.clamp(Number(f.ice.ps), 0.0, 300.0) : (rawNm * Math.max(0.0, rpm) / 7023.5))
                            br.emaNm = br.emaNm * 0.72 + rawNm * 0.28
                            br.emaPs = br.emaPs * 0.72 + rawPs * 0.28
                            var nm = (idling || br.emaNm < 5.0) ? 0.0 : br.emaNm
                            var ps = (idling || br.emaPs < 2.5) ? 0.0 : br.emaPs
                            if (br.liveStore) {
                                br.liveStore.torqueNm = nm
                                br.liveStore.powerPs = ps
                                br.liveStore.active = true
                            }
                            var tqiRaw = br.clamp(Math.round(nm / 400.0 * 100.0 / 0.390625), 0, 255)
                            AppNModeModel.slotTQI_ACOR(tqiRaw)
                            AppNModeModel.slotTQI(tqiRaw)
                            AppNModeModel.calculationPower()
                        }
                        if (!isNaN(f.ice.thr)) {
                            // calculationThrottle: pct = raw * 0.3906
                            var thrRaw = br.clamp(Math.round(thr / 0.3906), 0, 255)
                            AppNModeModel.slotPV_AV_CAN(thrRaw)
                        }
                        var gr = f.ice.gr !== undefined ? Number(f.ice.gr) : 0
                        var gs = f.ice.gs !== undefined ? Number(f.ice.gs) : -1
                        var gSel = (gs === 0) ? "P" : (gs === 7 ? "R" : (gs === 6 ? "N" : (gs === 8 ? "S" : "D")))
                        if (gr >= 1 && gr <= 7 && (gs === 5 || gs === 8 || gs < 0)) {
                            AppNModeModel.slotEMS_CurGr(gr)
                            AppNModeModel.gearPosLeftTxtImg = (gs === 8 ? "S" : "D")
                            AppNModeModel.gearPosRightTxtImg = String(gr)
                        } else if (gs >= 0) {
                            AppNModeModel.gearPosLeftTxtImg = ""
                            AppNModeModel.gearPosRightTxtImg = gSel
                        }
                    }
                } catch (e) {}
            })
        }
    }
}
