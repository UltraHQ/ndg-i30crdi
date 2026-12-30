// Tools card: IPS LCD Image-Retention / Burn-In Conditioning ("LCD-Massage"). 100% RAM-only QML.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property int selMode: 0       // 0=Auto-Mix, 1=RGBW, 2=Inversion, 3=Bars
    property int selMin: 5        // 2, 5, 10, 0 (infinite)
    property var modes: [
        { v: 0, t: "Auto-Mix" },
        { v: 1, t: "RGBW-Sweep" },
        { v: 2, t: "Inversion" },
        { v: 3, t: "Laufbalken" }
    ]
    property var durs: [
        { v: 2, t: "2 Min" },
        { v: 5, t: "5 Min" },
        { v: 10, t: "10 Min" },
        { v: 0, t: "Dauerhaft" }
    ]

    width: pg ? pg.cw : 1000; height: 236
    title: "LCD-Pflege & Burn-In Fix"
    note: "IPS Pixel-Massage · Vollbild · Auto-Stopp bei Fahrt"
    help: "Baut eingebrannte Geisterbilder (IPS Image Retention) durch gezieltes Entladen der Flüssigkristall-Zellen ab: RGBW-Subpixel-Vollaussteuerung, 10-Hz-Schachbrett-Polaritätswechsel und wandernde Kontrastbalken. Einmal tippen beendet sofort; bei Fahrt (> 2 km/h) stoppt es automatisch."

    // Mode selector row
    Row {
        x: 0; y: 0; spacing: 10
        Repeater {
            model: cc.modes
            Rectangle {
                width: (cc.width - 36 - 30) / 4; height: 44; radius: 14
                property bool sel: cc.selMode === modelData.v
                color: sel ? "#1E3A5F" : (mMa.pressed ? "#263042" : "#181E29")
                border.color: sel ? "#64B5F6" : "#26FFFFFF"; border.width: sel ? 2 : 1
                Text { anchors.centerIn: parent; color: sel ? "#FFFFFF" : "#C5D0E0"; font.family: sel ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 18; text: modelData.t }
                MouseArea { id: mMa; anchors.fill: parent; onClicked: cc.selMode = modelData.v }
            }
        }
    }

    // Duration selector + Start button row
    Row {
        x: 0; y: 56; spacing: 10
        Repeater {
            model: cc.durs
            Rectangle {
                width: 126; height: 48; radius: 14
                property bool sel: cc.selMin === modelData.v
                color: sel ? "#1B3B28" : (dMa.pressed ? "#263042" : "#181E29")
                border.color: sel ? "#5BD17A" : "#26FFFFFF"; border.width: sel ? 2 : 1
                Text { anchors.centerIn: parent; color: sel ? "#DCFFE5" : "#C5D0E0"; font.family: sel ? "HKMC_FONT_B" : "HKMC_FONT_R"; font.pixelSize: 18; text: modelData.t }
                MouseArea { id: dMa; anchors.fill: parent; onClicked: cc.selMin = modelData.v }
            }
        }
        Rectangle {
            width: Math.max(220, cc.width - 36 - (4 * 126) - (4 * 10)); height: 48; radius: 24
            color: goMa.pressed ? "#2C598E" : "#1F436E"
            border.color: "#64B5F6"; border.width: 2
            Text { anchors.centerIn: parent; color: "#FFFFFF"; font.family: "HKMC_FONT_B"; font.pixelSize: 20; text: "▶  LCD-Massage starten" }
            MouseArea {
                id: goMa; anchors.fill: parent
                onClicked: if (cc.hub && cc.hub.startLcdCare) cc.hub.startLcdCare(cc.selMode, cc.selMin * 60)
            }
        }
    }

    Text {
        x: 0; y: 120; width: parent.width; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
        text: "Im Stand starten (5 Min Auto-Mix empfohlen). Tippen irgendwo beendet sofort; stoppt automatisch ab > 2 km/h."
    }
}
