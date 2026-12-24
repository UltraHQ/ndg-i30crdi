// Tools card (module hub): 1-tap PIN-free Full Engineering Mode & Dealer Mode (with non-SOP dev menus unlocked). RAM-only.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property var modes: [
        { t: "Full Engineering Mode", d: "Opens hidden dev menu without 8-digit PIN + unlocks non-SOP pages (Mic/ECNR dB gain, DTCs, CPU temp, Wi-Fi debug).", f: "core.eng-full" },
        { t: "Dealer Mode", d: "Opens factory workshop menu without PIN (AVN fault codes, GPS/gyro dead-reckoning status, SW history).", f: "core.eng-dealer" }
    ]
    width: pg ? pg.cw : 1000; height: 214; title: "Hidden system menus"; note: "PIN-free · non-SOP unlocked · RAM-only"
    Row { x: 0; y: 0; spacing: 12
        Repeater { model: cc.modes
            Rectangle {
                id: sb; width: (cc.width - 36 - 12 * (cc.modes.length - 1)) / cc.modes.length; height: 146; radius: 14
                property string st: cc.pg ? cc.pg.runOf(modelData.f) : ""
                property bool on: cc.pg ? cc.pg.has(modelData.f) : false
                opacity: on || !cc.pg || !cc.pg.menuKnown ? 1 : 0.4
                color: sbMa.pressed ? "#3A3D44" : "#23252B"; border.color: st === "running" ? "#D9A441" : (st === "rc=0" ? "#3E8E55" : "#3A3D44")
                Text { x: 16; y: 14; width: parent.width - 32; elide: Text.ElideRight; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 23; text: modelData.t }
                Text { x: 16; y: 50; width: parent.width - 32; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 16; text: modelData.d }
                Text { x: 16; y: 112; width: parent.width - 32; elide: Text.ElideRight; color: sb.st !== "" ? cc.pg.stColor(sb.st) : "#5BD17A"
                       font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: sb.st !== "" ? cc.pg.stText(sb.st) : (sb.on ? "tap to open" : "not on this stick") }
                MouseArea { id: sbMa; anchors.fill: parent; onClicked: if (cc.pg) cc.pg.tap(modelData.f) }
            } } }
}
