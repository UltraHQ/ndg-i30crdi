// Tweaks card: Head Unit Dark / Light theme switcher (setting HU_THEME: 0=Factory, 1=Dark, 2=Light). RAM-only.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property int cur: pg ? pg.setting("HU_THEME", 0) : 0
    width: pg ? pg.cw : 1000; height: 156; title: "Display Theme (Dark / Light)"; note: "RAM-only · applies immediately"
    help: "Switches the infotainment system between Night (Dark) and Day (Light) GUI theme using the car's own NotifyThemeStatusChanged signal. RAM-only: reboot without the stick restores factory."
    Text { x: 0; y: 0; width: parent.width - 370; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Entertainment system color theme" }
    Row {
        x: parent.width - 354; y: -6; spacing: 8
        Repeater {
            model: [ { v: 0, l: "Factory" }, { v: 1, l: "Dark" }, { v: 2, l: "Light" } ]
            delegate: Rectangle {
                width: 112; height: 42; radius: 10
                color: cc.cur === modelData.v ? "#2E7D3E" : "#23262D"
                border.color: cc.cur === modelData.v ? "#5BD17A" : "#3A3E47"; border.width: 1
                Text { anchors.centerIn: parent; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 17; text: modelData.l }
                MouseArea { anchors.fill: parent; onClicked: if (cc.pg) cc.pg.pick("HU_THEME", modelData.v) }
            }
        }
    }
    Text { x: 0; y: 48; width: parent.width - 20; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Uses Hyundai's built-in Day/Night GUI theme signal. Stick out = factory." }
}
