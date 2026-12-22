    // ---- NDG N-Mode CRDi live bridge + 2024 Track UI + global Admin overlay (RAM-only, /app untouched) ----
    // Loaded from /tmp/.ndg_hs at runtime so any QML error only disables the bridge and never breaks AppHomeScreen.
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
        onLoaded: { if (item && item.hasOwnProperty("adminOverlay")) item.adminOverlay = ndgAdminOverlayLoader }
        onStatusChanged: { if (status === Loader.Error) { console.log("NDG nmode bridge: load error"); active = false } }
    }
