// Tweaks card: RAM-only Performance Boost v2 (compositor + UI/AA boost, CPU governor, deep safe background debloat).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "RAM Performance Boost & Safe Debloat"; note: "watchdog-safe · RAM-only"
    help: "Prioritizes Wayland compositor (weston nice -8) + AppHomeScreen & Android Auto (nice -5), upgrades powersave CPU governor, keeps QML/icons in RAM cache, and throttles unused services (CarPlay iAP2/mdnsd, 16.8 MB offline AppSDS, AppVH, MOFManager, DLT, media scanners) to nice +19 / idle I/O. Bluelink remote lock/unlock stays 100% working."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Boost Weston/UI/AA · CPU governor · throttle bloat" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("PERF_BOOST", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("PERF_BOOST", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Throttles AppSDS, AppVH, CarPlay, DMB & DLT without killing processes. Bluelink stays intact." }
}
