// Tweaks card: Dedicated Mac Dev & Debug Mode (disconnects Wireless Android Auto, opens 2.4 GHz Mac SoftAP + Desktop Web Console).
import QtQuick 2.3

NdgCard {
    id: cc
    property var pg: null
    property var hub: null
    property string mode: "off"
    property string apSsid: "i30-MacDev"
    property string apPsk: "i30crdi2026"
    property string apBand: "2.4GHz"
    property string apCh: "6"
    property int clients: 0
    property string msg: "Aus (Android Auto Modus)"
    property int holdUntil: 0
    property string holdTarget: ""

    property bool isOn: cc.mode === "on" || cc.mode === "starting"
    property bool isBusy: cc.mode === "starting" || cc.mode === "stopping"

    width: pg ? pg.cw : 1000; height: 214
    title: "Mac Dev & Debug Mode"
    note: "Trennt AA · Eigener 2.4-GHz Mac-Hotspot + Web-Konsole · RAM-only"
    help: "Schaltet Wireless Android Auto sauber ab (inkl. Bluetooth-SPP-Pause, damit das Handy nicht dazwischenfunkt) und öffnet einen eigenen Mac-kompatiblen 2,4-GHz-Hotspot (i30-MacDev) mit Widescreen-Web-Konsole, Live-UDS, Code-Executor und Mac-ZIP-Updater auf http://10.10.0.1. Beim Ausschalten startet Wireless Android Auto automatisch wieder."

    function parseKv(txt) {
        var o = {}, lines = (txt || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var eq = lines[i].indexOf("=")
            if (eq > 0) o[lines[i].substring(0, eq)] = lines[i].substring(eq + 1).replace(/\r/g, "")
        }
        return o
    }

    function refreshInfo() {
        try {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState !== XMLHttpRequest.DONE) return
                var kv = cc.parseKv(x.responseText || "")
                var m = kv.mode || "off"
                if (Date.now() < cc.holdUntil) {
                    if ((cc.holdTarget === "on" && (m === "starting" || m === "on")) ||
                        (cc.holdTarget === "off" && (m === "stopping" || m === "off"))) {
                        cc.holdUntil = 0
                    } else {
                        m = cc.holdTarget === "on" ? "starting" : "stopping"
                    }
                }
                cc.mode = m
                if (kv.ssid) cc.apSsid = kv.ssid
                if (kv.psk) cc.apPsk = kv.psk
                if (kv.band && kv.band !== "-") cc.apBand = kv.band
                if (kv.ch && kv.ch !== "-") cc.apCh = kv.ch
                cc.clients = kv.clients ? Number(kv.clients) : 0
                if (Date.now() >= cc.holdUntil && kv.msg) cc.msg = kv.msg
            }
            x.open("GET", "file:///tmp/.ndg_macdev_status", true)
            x.send()
        } catch (e) {}
    }

    function flip() {
        if (cc.isBusy || !cc.hub) return
        if (cc.mode === "on") {
            cc.holdTarget = "off"; cc.holdUntil = Date.now() + 8000
            cc.mode = "stopping"; cc.msg = "Beende Mac-Hotspot & starte Android Auto..."
            cc.hub.tap("core.mac-dev-off")
        } else {
            cc.holdTarget = "on"; cc.holdUntil = Date.now() + 12000
            cc.mode = "starting"; cc.msg = "Trenne Android Auto & starte i30-MacDev..."
            cc.hub.tap("core.mac-dev-on")
        }
    }

    Timer { interval: 1200; running: cc.visible; repeat: true; triggeredOnStart: true; onTriggered: cc.refreshInfo() }

    Text {
        x: 0; y: 0; width: parent.width - 104; elide: Text.ElideRight
        color: cc.mode === "on" ? (cc.clients > 0 ? "#5BD17A" : "#90CAF9") : (cc.isBusy ? "#E5B24C" : "#E6E8EA")
        font.family: "HKMC_FONT_B"; font.pixelSize: 21
        text: cc.mode === "on"
              ? (cc.clients > 0 ? ("● Mac verbunden (" + cc.clients + ")  ·  http://10.10.0.1") : "● Hotspot aktiv  ·  Warte auf Mac (http://10.10.0.1)")
              : (cc.isBusy ? ("◌ " + cc.msg) : ("○ " + cc.msg))
    }
    NdgToggle {
        x: parent.width - 86; y: -8
        on: cc.isOn
        busy: cc.isBusy
        onToggled: cc.flip()
    }

    Rectangle {
        x: 0; y: 42; width: parent.width; height: 66; radius: 14
        color: cc.mode === "on" ? "#152538" : "#181E29"
        border.color: cc.mode === "on" ? "#64B5F6" : "#26FFFFFF"; border.width: 1
        Text {
            x: 16; y: 8; width: parent.width - 32; elide: Text.ElideRight
            color: cc.mode === "on" ? "#E3F2FD" : "#9FB0C7"; font.family: "HKMC_FONT_B"; font.pixelSize: 20
            text: "WLAN: " + cc.apSsid + "   ·   Passwort: " + cc.apPsk + "   ·   " + cc.apBand + " Kanal " + cc.apCh
        }
        Text {
            x: 16; y: 37; width: parent.width - 32; elide: Text.ElideRight
            color: "#8FA0B8"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
            text: "Auf dem Mac mit '" + cc.apSsid + "' verbinden und im Browser http://10.10.0.1 (oder :8080) öffnen."
        }
    }

    Text {
        x: 0; y: 118; width: parent.width; elide: Text.ElideRight; color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
        text: "Ausschalten (hier oder im Mac-Browser) beendet den Dev-Hotspot und verbindet Wireless Android Auto automatisch neu."
    }
}
