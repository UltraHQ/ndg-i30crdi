// Tweaks card: RAM-only Performance Boost (prioritize UI & Android Auto, deprioritize background loggers/scanners, tune VM cache).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "RAM Performance Boost"; note: "watchdog-safe · RAM-only"
    help: "Raises CPU priority of AppHomeScreen and Android Auto (AppProjection) to nice -5, lowers background loggers/scanners (dlt, TmsVcrmApp, AppSDS, lightmediascanner) to nice +19 / idle I/O, and keeps QML/icons in RAM cache (vfs_cache_pressure=50). Bluelink remote lock/unlock is unaffected. Turning off or unplugging restores stock immediately."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Boost UI & Android Auto · throttle background bloat" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("PERF_BOOST", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("PERF_BOOST", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Never kills processes or modifies /app. Bluelink app lock/unlock stays 100% working." }
}
