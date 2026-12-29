// Tweaks card: Mobile WebUI over Wireless Android Auto Wi-Fi (http://10.10.0.1:8080).
// Shows live SSID & Wi-Fi password from /run/ndg_projection_ap/{ssid,psk} so the phone can join
// the normal Wi-Fi entry (Android isolates WifiNetworkSpecifier AA connections from Chrome).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property string apSsid: ""
    property string apPsk: ""
    property string webStat: ""
    property bool webUp: false
    width: pg ? pg.cw : 1000; height: 215; title: "Phone Web Interface"; note: "http://10.10.0.1:8080 · RAM-only"
    help: "Runs a RAM-only Material 3 web app on 10.10.0.1:8080 (firewall locked to 10.10.0.0/24). Because Android isolates Wireless-AA Wi-Fi from Chrome, connect once to the normal Wi-Fi entry using the SSID & password shown below and choose 'Stay connected' (no internet)."

    function readTxt(path, cb) {
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState === XMLHttpRequest.DONE) cb((x.responseText || "").replace(/[\r\n]+/g, ""))
            }
            x.open("GET", "file://" + path, true)
            x.send()
        } catch (e) {}
    }
    function refreshInfo() {
        readTxt("/run/ndg_projection_ap/ssid", function(s) { cc.apSsid = s })
        readTxt("/run/ndg_projection_ap/psk", function(s) { cc.apPsk = s })
        readTxt("/tmp/.ndg_web_status", function(s) {
            cc.webStat = s
            cc.webUp = s.indexOf("alive=1") >= 0 && s.indexOf("listen=1") >= 0
        })
    }
    Timer { interval: 3000; running: cc.visible; repeat: true; triggeredOnStart: true; onTriggered: cc.refreshInfo() }

    Text { x: 0; y: 0; width: parent.width - 100; elide: Text.ElideRight; color: cc.webUp ? "#7CE09B" : "#E6E8EA"; font.family: "HKMC_FONT_R"; font.pixelSize: 21
           text: (cc.webUp ? "● Aktiv: " : "○ Status: ") + "http://10.10.0.1:8080" + (cc.webStat !== "" && !cc.webUp ? (" (" + cc.webStat + ")") : "") }
    NdgToggle { x: parent.width - 86; y: -8; on: cc.pg ? cc.pg.setting("WEB_UI", 1) === 1 : true; onToggled: if (cc.pg) cc.pg.pick("WEB_UI", on ? 0 : 1) }

    Rectangle {
        x: 0; y: 42; width: parent.width; height: 64; radius: 14
        color: "#1A2230"; border.color: "#3364B5F6"; border.width: 1
        Text {
            x: 16; y: 8; width: parent.width - 32; elide: Text.ElideRight
            color: "#90CAF9"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
            text: cc.apSsid !== "" ? ("WLAN: " + cc.apSsid + "   ·   Passwort: " + (cc.apPsk !== "" ? cc.apPsk : "—")) : "WLAN-Hotspot startet… (warte auf Wireless AA)"
        }
        Text {
            x: 16; y: 36; width: parent.width - 32; elide: Text.ElideRight
            color: "#8FA0B8"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
            text: "Tipp: Einmal normal mit diesem WLAN verbinden ('Verbunden bleiben'), dann http://10.10.0.1:8080 öffnen."
        }
    }

    Text { x: 0; y: 116; width: parent.width; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
           text: "Android sperrt Browser auf der automatischen AA-Verbindung — über das normale WLAN oben klappt Chrome sofort." }
}
