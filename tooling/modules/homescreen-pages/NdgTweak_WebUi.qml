// Tweaks card: Mobile WebUI over Wireless Android Auto Wi-Fi (http://10.10.0.1:8080).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    width: pg ? pg.cw : 1000; height: 150; title: "Phone Web Interface"; note: "http://10.10.0.1:8080 · RAM-only"
    help: "Runs a tiny RAM-only Material 3 web app on the Wireless Android Auto Wi-Fi (10.10.0.1:8080, firewall restricted to 10.10.0.0/24). View live engine/DPF/48V/7-DCT gauges, scan & clear DTCs, and toggle all NDG tweaks directly from your phone."
    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21; text: "Open http://10.10.0.1:8080 on phone while on Wireless AA" }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("WEB_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("WEB_UI", on ? 0 : 1) }
    Text { x: 0; y: 46; width: parent.width - 100; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
           text: "Firewall-locked to local AA Wi-Fi (10.10.0.0/24). Add to Android home screen as a PWA." }
}
