// Full-screen IPS LCD Image-Retention / Burn-In Conditioning Overlay (100% RAM-only QML).
// Cycles through proven LCD subpixel discharge patterns:
//   0 = Auto-Mix (cycles RGBW full-field -> Checkerboard polarity inversion -> Sweeping luminance bars)
//   1 = RGBW Subpixel Sweep (pure R, G, B, W, K full-screen excitation)
//   2 = Polarity Inversion (alternating high-contrast grid & full-field black/white flip)
//   3 = Sweeping Bars (moving full-contrast vertical & horizontal bars across static UI zones)
// Safety: tap anywhere to stop immediately; auto-stops if vehicle speed > 2 km/h.
import QtQuick 2.3

Item {
    id: ov
    property var hub: null
    property int mode: 0          // 0=Auto, 1=RGBW, 2=Inversion, 3=Bars
    property int totalSec: 300    // 0 = infinite
    property int elapsedSec: 0
    property int tick: 0
    property int phase: 0         // active sub-pattern (1=RGBW, 2=Inversion, 3=Bars)
    property bool invertFlip: false
    property real barPos: 0.0
    property int hintCorner: 0

    readonly property var rgbwColors: ["#FF0000", "#00FF00", "#0000FF", "#FFFFFF", "#000000", "#00FFFF", "#FF00FF", "#FFFF00"]
    property color bgColor: "#000000"
    property bool prevShowStatusbar: true

    signal finished()

    Component.onCompleted: {
        try {
            if (typeof AppHomeModel !== "undefined" && AppHomeModel && AppHomeModel.showStatusbar !== undefined) {
                ov.prevShowStatusbar = !!AppHomeModel.showStatusbar
                AppHomeModel.showStatusbar = false
            }
        } catch (e) {}
        try {
            if (typeof AppHomeEngine !== "undefined" && AppHomeEngine && AppHomeEngine.requestShowStatusBarBG)
                AppHomeEngine.requestShowStatusBarBG(false)
        } catch (e) {}
    }

    Component.onDestruction: {
        try {
            if (typeof AppHomeModel !== "undefined" && AppHomeModel && AppHomeModel.showStatusbar !== undefined)
                AppHomeModel.showStatusbar = ov.prevShowStatusbar
        } catch (e) {}
        try {
            if (typeof AppHomeEngine !== "undefined" && AppHomeEngine && AppHomeEngine.requestShowStatusBarBG)
                AppHomeEngine.requestShowStatusBarBG(true)
        } catch (e) {}
    }

    function activePhase() {
        if (ov.mode !== 0) return ov.mode
        // Auto-Mix: rotate pattern every 12 seconds (RGBW -> Inversion -> Sweeping Bars)
        return (Math.floor(ov.elapsedSec / 12) % 3) + 1
    }

    function fmtTime(s) {
        var m = Math.floor(s / 60), r = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
    }

    // 100 ms conditioning driver (10 Hz)
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            // Auto-safety: stop immediately if the car starts moving
            var spd = 0
            if (ov.hub && ov.hub.f && ov.hub.f.spd !== undefined) spd = Number(ov.hub.f.spd)
            else if (ov.hub && ov.hub.c && ov.hub.c.SPD !== undefined) spd = Number(ov.hub.c.SPD)
            if (spd > 2.0) { ov.finished(); return }

            ov.tick++
            ov.phase = ov.activePhase()

            if (ov.phase === 1) {
                // RGBW full-field subpixel sweep (400 ms per primary color)
                var ci = Math.floor(ov.tick / 4) % ov.rgbwColors.length
                ov.bgColor = ov.rgbwColors[ci]
            } else if (ov.phase === 2) {
                // Polarity inversion (10 Hz black/white & checkerboard flip to discharge trapped DC charge)
                ov.invertFlip = !ov.invertFlip
                ov.bgColor = ov.invertFlip ? "#FFFFFF" : "#000000"
            } else {
                // Sweeping high-contrast luminance bars
                ov.bgColor = "#000000"
                ov.barPos = (ov.barPos + 0.045) % 1.0
            }
        }
    }

    // 1 s countdown + drifting HUD pill (so the hint itself never stays static!)
    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: {
            ov.elapsedSec++
            if (ov.elapsedSec % 8 === 0) ov.hintCorner = (ov.hintCorner + 1) % 4
            if (ov.totalSec > 0 && ov.elapsedSec >= ov.totalSec) ov.finished()
        }
    }

    // Base full-screen color layer
    Rectangle {
        anchors.fill: parent
        color: ov.bgColor
    }

    // Phase 2: High-contrast alternating checkerboard grid (flips polarity every 100 ms)
    Grid {
        visible: ov.phase === 2
        anchors.fill: parent
        columns: 24
        rows: 9
        Repeater {
            model: 216
            Rectangle {
                width: Math.ceil(ov.width / 24)
                height: Math.ceil(ov.height / 9)
                property bool odd: ((Math.floor(index / 24) + (index % 24)) % 2) === 1
                color: (odd !== ov.invertFlip) ? "#FFFFFF" : "#000000"
            }
        }
    }

    // Phase 3: Sweeping high-contrast vertical & horizontal luminance bands
    Item {
        visible: ov.phase === 3
        anchors.fill: parent
        Repeater {
            model: 6
            Rectangle {
                y: 0; height: ov.height
                width: Math.ceil(ov.width / 6)
                x: ((index / 6.0 + ov.barPos) % 1.0) * ov.width - width * 0.25
                color: (index % 3 === 0) ? "#FFFFFF" : ((index % 3 === 1) ? "#2277FF" : "#000000")
            }
        }
        Rectangle {
            x: 0; width: ov.width; height: 110
            y: ov.barPos * (ov.height - height)
            color: "#CCFFFFFF"
        }
    }

    // Subtle drifting status pill (moves across 4 corners every 8 s so it never causes retention itself)
    Rectangle {
        width: 380; height: 48; radius: 24
        color: "#AA0B0E14"; border.color: "#55FFFFFF"; border.width: 1
        x: (ov.hintCorner === 0 || ov.hintCorner === 3) ? 36 : (ov.width - width - 36)
        y: (ov.hintCorner === 0 || ov.hintCorner === 1) ? 36 : (ov.height - height - 36)
        Behavior on x { NumberAnimation { duration: 600; easing.type: Easing.InOutCubic } }
        Behavior on y { NumberAnimation { duration: 600; easing.type: Easing.InOutCubic } }

        Text {
            anchors.centerIn: parent
            color: "#E8EEF7"; font.family: "HKMC_FONT_B"; font.pixelSize: 18
            text: {
                var rem = ov.totalSec > 0 ? ov.fmtTime(Math.max(0, ov.totalSec - ov.elapsedSec)) : ov.fmtTime(ov.elapsedSec)
                var pName = ov.phase === 1 ? "RGBW" : (ov.phase === 2 ? "Inversion" : "Laufbalken")
                return "LCD-Massage · " + pName + " · " + rem + "  (Tippen = Stop)"
            }
        }
    }

    // Tap anywhere to exit immediately
    MouseArea {
        anchors.fill: parent
        onClicked: ov.finished()
    }
}
