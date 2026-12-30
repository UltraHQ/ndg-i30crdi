// Tweaks -> MATERIAL REDESIGNS: Material 3 Split-Screen Widgets (Clock & Call right-side 1/3 panels).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 132; title: "Material Split-Screen Widgets"; note: "Rechte 1/3-Leiste · RAM-only"
    help: "Gestaltet die rechte Split-Screen-Digitaluhr (Material You Card mit Datums-Pill) und das Anruf-Widget im selben dunklen Material-3-Look wie die Song-Anzeige."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material You Digitaluhr & Anruf-Karte im Split-Screen" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_WIDGETS", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_WIDGETS", on ? 0 : 1) }
    Text { x: 0; y: 40; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Greift beim nächsten Umschalten des rechten Split-Screen-Widgets." }
}
