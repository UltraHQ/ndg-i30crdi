// Tweaks -> MATERIAL REDESIGNS: Material 3 Bluetooth Call & Popup UI (BluetoothHMI/qml/new2.0).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 132; title: "Material Bluetooth-Anruf & Popups"; note: "BluetoothHMI · RAM-only"
    help: "Ersetzt Hintergrund, Popup-Buttons und Anruf-Tasten (Grün Annehmen / Rot Auflegen) im Bluetooth-Telefon-Screen durch abgerundete Material-3-Dark-Pills."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Dunkler Call-Screen & runde Annehmen-/Auflegen-Pills" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_CALL", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_CALL", on ? 0 : 1) }
    Text { x: 0; y: 40; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Greift beim nächsten Öffnen des Telefon-Screens / eingehenden Anruf." }
}
