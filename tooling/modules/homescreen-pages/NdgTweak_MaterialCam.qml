// Tweaks card: Material 3 Reverse Camera UI + safety warning text removed.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Material Reverse Camera"; note: "AppCamera · RAM-only"
    help: "Redesigns the reverse camera sidebar & buttons into sleek Material 3 dark squircle pills, softens the PDC panel background, and removes the 'Check surroundings' warning text overlay. Toggling off restores stock immediately."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material 3 camera buttons, dark surface & no safety warning text" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_CAM", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_CAM", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Applies live to AppCamera (reloads cleanly via AppLauncher; toggle off for 100% stock)." }
}
