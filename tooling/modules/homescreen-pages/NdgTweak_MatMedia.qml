// Tweaks -> MATERIAL REDESIGNS: Material 3 Built-in Media / Radio / BT Audio Player (AppMediaPlayer).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 132; title: "Material Radio- & Media-Player"; note: "AppMediaPlayer · RAM-only"
    help: "Dunkler Material-3-Hintergrund mit sanft geblurrtem Cover-Art-Backdrop und runden Tonal-Buttons für den eingebauten Radio-/DAB-/USB-/BT-Player."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E8EEF7"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Dunkler Cover-Blur-Hintergrund & Material-Player-Tasten" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("MATERIAL_MEDIA", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("MATERIAL_MEDIA", on ? 0 : 1) }
    Text { x: 0; y: 40; width: parent.width - 100; elide: Text.ElideRight; color: "#8A97AA"; font.family: "HKMC_FONT_R"; font.pixelSize: 15; text: "Greift beim nächsten Öffnen von Radio / Medien." }
}
