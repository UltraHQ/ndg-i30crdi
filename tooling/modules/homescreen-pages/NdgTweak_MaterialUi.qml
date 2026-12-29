// Tweaks card: Material 3 System Popups & Right-Side Next-Track Card (Welcome Screen & Top Bar stay 100% stock).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Material Popups & Song-Overlay"; note: "SystemPopup & MediaWidget · RAM-only"
    help: "Material 3 Dark Design für alle System-Popups & Anruf-Dialoge sowie das rechte 'Nächstes Lied'-Slide-in-Overlay. Willkommens-Screen, Top-Statusleiste und Kamera bleiben 100 % original Stock."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material 3 System-Popups & rechtes Song-Overlay" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Willkommens-Screen, Top-Bar & Kamera bleiben 100 % Stock (maximal stabil)." }
}
