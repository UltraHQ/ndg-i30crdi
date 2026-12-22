    // ---- NDG hub entry (RAM-only, injected by payload.sh; vendor file is bind-mounted, /app untouched) ----
    // Only this small block lives in the vendor screen. The pages load from /tmp/.ndg_hs at runtime, so a
    // mistake in them makes the Loader fail (status Error) instead of breaking the Settings grid.
    Rectangle {
        id: ndgHubTile
        z: 150
        x: root.width - 300
        y: 100
        width: 260
        height: 64
        radius: 10
        visible: !root.customizeMode
        color: ndgHubTileMa.pressed ? "#1E3A1E" : "#12361B"
        border.color: "#7CF08A"
        border.width: 2
        Text { anchors.centerIn: parent; color: "#7CF08A"; font.pixelSize: 28; text: "NDG ▶" }
        MouseArea { id: ndgHubTileMa; anchors.fill: parent; onClicked: ndgHubLoader.active = true }
        Connections { target: root; onVisibleChanged: { if (!root.visible) ndgHubLoader.active = false } }
    }
    Loader {
        id: ndgHubLoader
        z: 2000
        anchors.fill: parent
        active: false
        source: "file:///tmp/.ndg_hs/NdgHub.qml"
        onStatusChanged: { if (status === Loader.Error) { console.log("NDG hub: load error"); active = false } }
    }
    Connections {
        target: ndgHubLoader.item
        ignoreUnknownSignals: true
        onCloseRequested: ndgHubLoader.active = false
    }
    // Non-blocking auto-dismiss banner for Motor Warm alert (no click required; fades out after 6 s)
    Rectangle {
        id: ndgWarmBanner
        z: 2500
        anchors.horizontalCenter: parent.horizontalCenter
        y: 104
        width: 560; height: 68; radius: 16
        visible: opacity > 0.01
        opacity: 0
        color: "#E8102618"
        border.color: "#5BD17A"; border.width: 2
        property string lastSeen: ""
        property string bannerText: "MOTOR WARM"
        Behavior on opacity { NumberAnimation { duration: 250 } }
        Text {
            anchors.centerIn: parent
            color: "#E8F9EC"; font.pixelSize: 24; font.bold: true
            text: ndgWarmBanner.bannerText
        }
        Timer { id: ndgWarmHide; interval: 6000; repeat: false; onTriggered: ndgWarmBanner.opacity = 0 }
        Timer {
            interval: 1000; running: true; repeat: true
            onTriggered: {
                try {
                    var x = new XMLHttpRequest()
                    x.onreadystatechange = function() {
                        if (x.readyState === XMLHttpRequest.DONE) {
                            var t = (x.responseText || "").trim()
                            if (t !== "" && t !== ndgWarmBanner.lastSeen) {
                                ndgWarmBanner.lastSeen = t
                                var p = t.split("|")
                                var deg = p.length > 1 ? p[1] : "90"
                                ndgWarmBanner.bannerText = "MOTOR WARM  ·  Öl " + deg + " °C"
                                ndgWarmBanner.opacity = 1
                                ndgWarmHide.restart()
                            }
                        }
                    }
                    x.open("GET", "file:///tmp/.ndg_oil_warm_banner", true); x.send()
                } catch (e) {}
            }
        }
    }
