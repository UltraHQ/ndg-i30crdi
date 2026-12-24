// Tweaks card: Instant UI (0 ms menu/popup transitions & removes 150-400 ms touch-input lock during animations).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Instant UI (0 ms Animations)"; note: "removes touch-lock · RAM-only"
    help: "Bypasses Hyundai's 150-400 ms slide/fade menu transitions (QMainScreenAnimation, QMainScrFadeInAnimation, QPopupAnimationItem) and removes the touch-input lock while screens open. Toggling off unmounts the bind-mounts live."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Zero-delay menu & popup transitions (no touch lock)" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("INSTANT_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("INSTANT_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Applies immediately to newly opened menus, popups, and N-Mode tabs." }
}
