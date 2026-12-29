// Tweaks card: Reverse Camera Safety Warning Text Removal (keeps 100% stock camera UI & video).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Rückfahrkamera Warntext ausblenden"; note: "AppCamera · RAM-only"
    help: "Blendet nur den oberen Sicherheitshinweis in der Rückfahrkamera aus und lässt Design, Buttons & Kamerabild 100 % original. Greift beim nächsten Systemstart (startet AppCamera niemals im Betrieb neu)."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Nur oberen Warntext ausblenden (Stock-Kamera-Design behalten)" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_CAM", 0) === 1 : false; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_CAM", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Standardmäßig AUS; greift ab dem nächsten Start ohne AppCamera-Neustart (kein schwarzes Bild)." }
}
