// Tweaks -> SYSTEM: 90 °C Optimal Engine Oil Temperature Top-OSD Popup & NDG OSD Notification API.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 162; title: "90 °C Öltemperatur-Popup & OSD-API"; note: "AppOSDManager · C-CAN OIL_C"
    help: "Zeigt automatisch oben ein Material-3-Popup (grüner Statuspunkt + 'Optimale Öltemperatur erreicht (90°C)'), sobald der Motor während der Fahrt von kalt auf 90 °C warmgefahren wurde (kein Spam bei Warmstart). Stellt außerdem ndg_notify & /api/notify als eigene Popup-API bereit."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Benachrichtigung senden, sobald 90 °C Öltemperatur erreicht sind" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("OIL_WARM_NOTIFY", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("OIL_WARM_NOTIFY", on ? 0 : 1) }
    Text { x: 0; y: 48; width: parent.width - 260; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "CLI: ndg_notify \"Text\" --tag \"MOTOR\" --style oil · Web: /api/notify" }
    Rectangle {
        x: parent.width - 236; y: 40; width: 236; height: 40; radius: 20
        color: tstMa.pressed ? "#1E6638" : "#183B28"
        border.color: "#5BD17A"; border.width: 1
        Text { anchors.centerIn: parent; color: "#D9FCE3"; font.family: "HKMC_FONT_B"; font.pixelSize: 16; text: "Test-Popup anzeigen" }
        MouseArea { id: tstMa; anchors.fill: parent; onClicked: if (cc.hub) cc.hub.tap("core.notify") }
    }
}
