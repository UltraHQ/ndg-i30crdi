    // ---- NDG N-Mode CRDi live bridge + 2024 Track UI toggle (RAM-only, /app untouched) ----
    // Loaded from /tmp/.ndg_hs at runtime so any QML error only disables the bridge and never breaks AppHomeScreen.
    Loader {
        id: ndgNModeBridgeLoader
        active: true
        source: "file:///tmp/.ndg_hs/NdgNModeBridge.qml"
        onStatusChanged: { if (status === Loader.Error) { console.log("NDG nmode bridge: load error"); active = false } }
    }
