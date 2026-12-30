// Tweaks -> MATERIAL REDESIGNS: Material 3 Home Screen App Tiles & Submenu List Pills (AppHomeScreen).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 132; title: "Material Home-Screen Kacheln"; note: "AppHomeScreen · RAM-only"
    help: "Verwandelt die App-Kacheln im Hauptmenü sowie Submenü-Karten und Listen-Zeilen in abgerundete dunkle Material-3-Karten mit blauem Fokus-/Press-Highlight. Top-Bar bleibt 100 % Stock."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Abgerundete Material-3-Karten für Menü-Kacheln & Listen" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_HOME", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_HOME", on ? 0 : 1) }
    Text { x: 0; y: 40; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Aktiv ab nächstem Menü-Öffnen bzw. nach Tools › HomeScreen Reload." }
}
