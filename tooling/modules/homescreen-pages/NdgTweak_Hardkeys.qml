// Tweaks card: remap physical front-panel MEDIA -> Admin menu and NAV -> Factory N-Mode (RAM-only).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property string lastKey: "waiting..."
    width: pg ? pg.cw : 1000; height: 150; title: "Physical button remap (MEDIA / NAV)"
    note: cc.lastKey
    help: "Maps the physical MEDIA button on the dashboard to open/close the Admin menu (NDG Hub) from any screen, and maps the physical NAV button to jump straight into Hyundai's Factory N-Mode. Turn off to restore stock MEDIA and NAV behavior immediately."
    Timer {
        interval: 800; running: cc.visible; repeat: true; triggeredOnStart: true
        onTriggered: if (cc.pg) cc.pg.readTo("/tmp/.ndg_hardkey.last", function(t) { if (t) cc.lastKey = t.replace(/^\s+|\s+$/g, "") })
    }
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "MEDIA button -> Admin menu · NAV button -> N-Mode" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("HARDKEY_REMAP", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("HARDKEY_REMAP", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Press MEDIA again to close Admin. Note top-right shows live key codes seen." }
}
