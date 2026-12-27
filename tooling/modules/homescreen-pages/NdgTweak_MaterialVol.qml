// Tweaks card: Material 3 Volume Slider OSD (centered dark pill with smooth fade & animated bar).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Material Volume & Media OSD"; note: "AppOSDManager · RAM-only"
    help: "Replaces the stock grey top volume bar and next-track media banner with sleek centered Material 3 dark pills, smooth fade/slide animations, and fluid bar easing. Restarts only AppOSDManager (no black screen); toggling off restores stock immediately."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Material 3 pills for volume slider & next-track media banner" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_VOL", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_VOL", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Applies live to volume & next-track OSD (restarts AppOSDManager cleanly without touching HomeScreen)." }
}
