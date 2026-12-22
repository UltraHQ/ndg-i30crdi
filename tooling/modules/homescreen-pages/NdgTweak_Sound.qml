// Tweaks card: unhide Bass Boost (POWER_BASS 0x0b) & Live Dynamic (0x1f) in Hyundai's Setup -> Sound -> Advanced (RAM-only).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Hidden Sound settings (experimental)"; note: "Setup -> Sound -> Advanced"
    help: "Unhides Hyundai's built-in Bass Boost (MICOM SetAudioSetup 0x0b) and Live Dynamic (0x1f) toggles inside Setup -> Sound -> Advanced via RAM bind-mount. Whether the internal amplifier DSP reacts depends on your head unit's AMP/MICOM firmware. Safe to test; turning this off or unplugging restores stock."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Show Bass Boost & Live Dynamic in Sound -> Advanced" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("SOUND_HIDDEN_UI", 0) === 1 : false; onToggled: if (cc.pg) cc.pg.pick("SOUND_HIDDEN_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Applies immediately when you next open Setup -> Sound -> Advanced. RAM-only." }
}
