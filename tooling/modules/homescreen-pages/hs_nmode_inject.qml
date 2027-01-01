    // ---- NDG N-Mode CRDi live bridge + 2024 Track UI + global Admin overlay (RAM-only, /app untouched) ----
    // Loaded from /tmp/.ndg_hs at runtime so any QML error only disables the bridge and never breaks AppHomeScreen.
    // ndgLive lives in main.qml root scope so all N-Mode widgets & G-Force screens read smoothed C-CAN values directly,
    // completely immune to C++ QCANControllerListener overwriting AppNModeModel with zeroed M-CAN 0x15F/YRS11 frames.
    QtObject {
        id: ndgLive
        property bool active: false
        property double spdKmh: 0.0
        property double latG: 0.0
        property double lonG: 0.0
        property point gPt: Qt.point(0, 0)
        property int gTick: 0
        property double turboKpa: 0.0
        property double powerPs: 0.0
        property double torqueNm: 0.0
    }
    Loader {
        id: ndgAdminOverlayLoader
        z: 2000
        anchors.fill: parent
        active: false
        source: "file:///tmp/.ndg_hs/NdgHub.qml"
        onStatusChanged: { if (status === Loader.Error) { console.log("NDG admin overlay: load error"); active = false } }
    }
    Connections {
        target: ndgAdminOverlayLoader.item
        ignoreUnknownSignals: true
        onCloseRequested: ndgAdminOverlayLoader.active = false
    }
    Loader {
        id: ndgNModeBridgeLoader
        active: true
        source: "file:///tmp/.ndg_hs/NdgNModeBridge.qml"
        onLoaded: {
            if (item && item.hasOwnProperty("adminOverlay")) item.adminOverlay = ndgAdminOverlayLoader
            if (item && item.hasOwnProperty("liveStore")) item.liveStore = ndgLive
        }
        onStatusChanged: { if (status === Loader.Error) { console.log("NDG nmode bridge: load error"); active = false } }
    }
