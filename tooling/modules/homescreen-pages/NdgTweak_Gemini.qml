// Tweaks card: map 1x short press of the steering-wheel Voice (PTT) button directly to Android Auto / Gemini.
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Steering-wheel Voice -> Gemini (1x tap)"; note: "experimental · RAM-only"
    help: "When Android Auto is connected, a single short press of the steering-wheel Voice button (PTT 0x41) immediately sends the Long-Press VR trigger to AppProjection so Gemini opens without holding the button. Turn off to restore stock short-press behavior."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Short-press steering Voice button -> Gemini (Android Auto)" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("GEMINI_SHORT_VR", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("GEMINI_SHORT_VR", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Sends PTT long-press (0x198) to AppProjection on short tap when AA is active." }
}
