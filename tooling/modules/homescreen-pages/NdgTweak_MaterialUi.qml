// Tweaks card: Material 3 System UI Overhaul (Welcome greeting, Popups, Standby Clock & Right-Side Next-Track Card).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Material System-UI & Begrüßung"; note: "Systemweite QML · RAM-only"
    help: "Material 3 Dark Design für Begrüßungs-/Profilwechsel-Screen ('Guten Morgen/Tag/Abend, Emre' statt Warntext), alle System-Popups & Anruf-Banner, Standby-Digitaluhr und das rechte 'Nächstes Lied'-Slide-in-Overlay. Statusleiste bleibt 100 % Stock."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material 3 Popups, Standby-Uhr, Song-Overlay rechts & 'Guten Morgen, Emre'" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Top-Statusleiste bleibt original Stock. Popups & rechtes Song-Overlay werden live aktualisiert." }
}
