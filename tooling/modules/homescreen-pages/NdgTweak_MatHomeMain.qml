// Tweaks -> MATERIAL REDESIGNS: Material 3 Left HomeScreen (Clock + Date/Oil Pills + Glass Songbalken + Seamless Map Gradient).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 158; title: "Material Haupt-Homescreen (Uhr · Song · Map)"; note: "AppHomeScreen · RAM-only"
    help: "Redesignt den ganz linken Homescreen (Wischen nach links): Große Material-3-Digitaluhr mit Datums- & Live-Öltemp-Chip, abgerundete Glas-Songkarte mit Material-Fortschritts-/Streaming-Balken und butterweicher Übergangs-Gradient zur Live-Karte rechts."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material-3-Uhr, Glas-Songbalken & weicher Karten-Gradient" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_HOMEMAIN", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_HOMEMAIN", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 270; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Nach dem Umschalten kurz HomeScreen neu laden:" }
    Rectangle {
        x: parent.width - 252; y: 38; width: 252; height: 40; radius: 20
        color: rlMa.pressed ? "#27476E" : "#1B283C"
        border.color: "#64B5F6"; border.width: 1
        Text { anchors.centerIn: parent; color: "#E3F2FD"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "HomeScreen neu laden" }
        MouseArea { id: rlMa; anchors.fill: parent; onClicked: if (cc.hub) cc.hub.tap("core.reload-homescreen") }
    }
}
