// Tweaks card: Speed-Dependent Real Hardware Volume (0..210 km/h, silent OSD on auto-steps).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property int mode: cc.pg ? cc.pg.setting("SPEED_VOL", 2) : 2
    property var st: ({})
    property var opts: [
        { v: 0, t: "Aus" },
        { v: 1, t: "Sanft (+5)" },
        { v: 2, t: "Mittel (+9)" },
        { v: 3, t: "Stark (+13)" }
    ]

    width: pg ? pg.cw : 1000; height: 210
    title: "Dynamische Lautstärke (0–210 km/h)"
    note: "Echte Hardware-Lautstärke · ohne EQ · ohne OSD-Leiste · RAM-only"
    help: "Erhöht die echte System-/Amp-Lautstärke stufenlos anhand der CAN-Geschwindigkeit bis 210 km/h (ohne den Klang per EQ zu verzerren). Automatische Anpassungen blenden die Lautstärke-Leiste komplett aus; manuelles Drehen am Regler oder Lenkrad zeigt die Leiste normal an und aktualisiert sofort deine Basis-Lautstärke. Tipp: Werks-SDVC in den Ton-Einstellungen ausschalten."

    function pollSt() {
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState === XMLHttpRequest.DONE) {
                    try { var j = JSON.parse(x.responseText); if (j) cc.st = j } catch (e) {}
                }
            }
            x.open("GET", "file:///tmp/.ndg_svol_status.json", true)
            x.send()
        } catch (e) {}
    }
    Timer { interval: 1500; running: cc.visible; repeat: true; triggeredOnStart: true; onTriggered: cc.pollSt() }

    Text {
        x: 0; y: 0; width: parent.width; elide: Text.ElideRight
        color: cc.mode === 0 ? "#8A97AA" : (cc.st.paused ? "#E5B24C" : "#7CE09B")
        font.family: "HKMC_FONT_B"; font.pixelSize: 20
        text: {
            if (cc.mode === 0) return "○ Aus — manuelle Lautstärke"
            if (cc.st.paused) return "◌ Pausiert (Lautstärke auf 0 / Stumm)"
            if (cc.st.known) return "● Aktiv  ·  " + Math.round(cc.st.spd || 0) + " km/h  ·  Basis " + cc.st.base + " + " + cc.st.boost + "  →  Vol " + cc.st.cur
            return "● Aktiv  ·  " + Math.round(cc.st.spd || 0) + " km/h  ·  Warte auf Lautstärke-Wert"
        }
    }

    Row {
        x: 0; y: 40; spacing: 10
        Repeater {
            model: cc.opts
            Rectangle {
                width: (cc.width - 36 - 30) / 4; height: 50; radius: 14
                property bool sel: cc.mode === modelData.v
                color: sel ? "#1E3A5F" : (ma.pressed ? "#263042" : "#181E29")
                border.color: sel ? "#64B5F6" : "#26FFFFFF"; border.width: sel ? 2 : 1
                Text {
                    anchors.centerIn: parent
                    color: sel ? "#FFFFFF" : "#C5D0E0"
                    font.family: sel ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 19
                    text: modelData.t
                }
                MouseArea { id: ma; anchors.fill: parent; onClicked: if (cc.pg) cc.pg.pick("SPEED_VOL", modelData.v) }
            }
        }
    }

    Text {
        x: 0; y: 104; width: parent.width; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
        text: "Auto-Schritte bleiben unsichtbar (mit Material Volume AN). Drehregler/Lenkrad passt jederzeit deine Basis an."
    }
}
