// Tweaks -> MATERIAL REDESIGNS: Smooth 60 FPS Motion & Touch Engine (SMOOTH_UI).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 158; title: "Smooth 60 FPS Animationen & Touch-Physik"; note: "Systemweit · RAM-only"
    help: "Ersetzt Hyundais ruckelige 4-Frame-Sprünge (960 px Easing.InCubic), harte Swipe-Stopps (Deceleration 35000/50000), 100 ms Touch-Delay und zeilenweises Listen-Einrasten durch moderne Material-3-OutCubic-Glides (56 px / 205 ms) und weiche 60-FPS-Scroll-Trägheit in HomeScreen, Einstellungen, Media & Bluetooth."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material-3-Übergänge, weiches Wischen & flüssiges Listen-Scrollen" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("SMOOTH_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("SMOOTH_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 270; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Nach dem Umschalten kurz HomeScreen neu laden:" }
    Rectangle {
        x: parent.width - 252; y: 38; width: 252; height: 40; radius: 20
        color: rlMa.pressed ? "#27476E" : "#1B283C"
        border.color: "#64B5F6"; border.width: 1
        Text { anchors.centerIn: parent; color: "#E3F2FD"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "HomeScreen neu laden" }
        MouseArea { id: rlMa; anchors.fill: parent; onClicked: if (cc.hub) cc.hub.tap("core.reload-homescreen") }
    }
}
