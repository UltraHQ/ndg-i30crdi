// Live Audio Stats & Spectrum Analyzer page (dB SPL, RMS/Peak, Clipping, 8-Band Spectrum, Bass/Mid/Treble + Sound tweaks).
// Captures shared ALSA dsnoop cabin mic (mic_16k_stereo) on demand — measures ALL sources (FM/DAB, BT, AA, USB, N-Sound).
import QtQuick 2.3

NdgActionPage {
    id: pg
    property var aud: ({})
    property bool live: aud && aud.run === 1
    property var bands: (aud && aud.b && aud.b.length === 8) ? aud.b : [0,0,0,0,0,0,0,0]
    property var peaks: (aud && aud.bp && aud.bp.length === 8) ? aud.bp : [0,0,0,0,0,0,0,0]
    readonly property var bandLabels: ["45", "85", "160", "400", "1k", "2.4k", "4.8k", "7k"]

    function pollAudio() {
        pg.readTo("/tmp/.ndg_audio.json", function(t) {
            if (!t) return
            try { var j = JSON.parse(t); if (j) pg.aud = j } catch (e) {}
        })
    }
    Timer { interval: 70; running: pg.visible; repeat: true; triggeredOnStart: true; onTriggered: pg.pollAudio() }

    Flickable {
        id: fl; x: 0; y: 0; width: pg.width; height: pg.height - 26
        contentWidth: pg.width; contentHeight: col.y + col.height + 14; clip: true
        flickableDirection: Flickable.VerticalFlick; boundsBehavior: Flickable.StopAtBounds

        Text { id: ttl; x: 0; y: 0; text: "Audio Stats"; color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 34 }
        Text { id: subT; x: ttl.width + 18; y: 12; text: "live 8-band spectrum · dB · clipping · bass/mid/treble (all sources)"
               color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 20 }
        Text { x: subT.x + subT.width + 20; y: 14; width: pg.cw - x; elide: Text.ElideRight
               color: "#9FE0A0"; font.family: "HKMC_FONT_R"; font.pixelSize: 17; text: pg.hub ? pg.hub.tapMsg : "" }

        Column {
            id: col; x: 0; y: 52; width: pg.cw; spacing: 12

            // ==================== ROW 1: CONTROLS + LIVE dB / CLIPPING ====================
            Row {
                width: pg.cw; spacing: 12

                NdgCard {
                    width: Math.floor((pg.cw - 12) * 0.56); height: 222; title: "Live Level · Clipping · Dynamics"
                    note: pg.live ? "16 kHz shared dsnoop · LIVE" : (pg.aud && pg.aud.err ? pg.aud.err : "stopped — tap Start")

                    Row {
                        x: 0; y: 4; spacing: 26
                        Column {
                            Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: "CABIN SPL (EST.)" }
                            Text { color: "#F4F5F6"; font.family: "HKMC_FONT_B"; font.pixelSize: 44
                                   text: pg.live ? (Number(pg.aud.spl).toFixed(0) + " dB") : "-- dB" }
                        }
                        Column {
                            Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: "RMS / PEAK (dBFS)" }
                            Text { color: "#7CF08A"; font.family: "HKMC_FONT_B"; font.pixelSize: 26
                                   text: pg.live ? (Number(pg.aud.rms).toFixed(1) + " / " + Number(pg.aud.pkh).toFixed(1)) : "-- / --" }
                            Text { color: "#A3A8AE"; font.family: "HKMC_FONT_R"; font.pixelSize: 16
                                   text: "Crest (Dynamik): " + (pg.live ? (Number(pg.aud.crest).toFixed(1) + " dB") : "--") }
                        }
                        Column {
                            Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 14; text: "CLIPPING" }
                            Rectangle {
                                width: 150; height: 42; radius: 8
                                color: (pg.live && pg.aud.clip === 1) ? "#6B1A1A" : "#17261C"
                                border.color: (pg.live && pg.aud.clip === 1) ? "#FF5C5C" : "#3E5A46"; border.width: 2
                                Text {
                                    anchors.centerIn: parent; font.family: "HKMC_FONT_B"; font.pixelSize: 20
                                    color: (pg.live && pg.aud.clip === 1) ? "#FF8A8A" : "#7CF08A"
                                    text: (pg.live && pg.aud.clip === 1) ? "CLIPPING!" : "CLEAN"
                                }
                            }
                            Text { color: "#8A8F96"; font.family: "HKMC_FONT_R"; font.pixelSize: 15
                                   text: "events: " + (pg.live ? pg.aud.clips : 0) }
                        }
                    }

                    Row {
                        x: 0; y: 112; spacing: 14
                        NdgActionPill { width: 195; text: "Start Analyzer"; f: "audio-stats.start"; pgRef: pg }
                        NdgActionPill { width: 175; text: "Stop Analyzer"; f: "audio-stats.stop"; pgRef: pg }
                    }
                }

                NdgCard {
                    width: Math.floor((pg.cw - 12) * 0.44); height: 222; title: "Bass · Mid · Treble & Sound Tweaks"
                    note: "live energy balance"

                    Column {
                        x: 0; y: 0; width: parent.width; spacing: 5
                        NdgRow { label: "Bass (45–160 Hz)"; value: pg.live ? (Math.round(pg.aud.bass) + " %") : "--"; src: "" }
                        NdgBarMeter { width: parent.width; value: pg.live ? pg.aud.bass : 0; max: 100; fill: "#6AB4F0" }
                        NdgRow { label: "Mids (400–2.4k Hz)"; value: pg.live ? (Math.round(pg.aud.mid) + " %") : "--"; src: "" }
                        NdgBarMeter { width: parent.width; value: pg.live ? pg.aud.mid : 0; max: 100; fill: "#5BD17A" }
                        NdgRow { label: "Treble (4.8–7k Hz)"; value: pg.live ? (Math.round(pg.aud.treb) + " %") : "--"; src: "" }
                        NdgBarMeter { width: parent.width; value: pg.live ? pg.aud.treb : 0; max: 100; fill: "#D9A441" }
                    }
                }
            }

            // ==================== ROW 2: 8-BAND REAL-TIME SPECTRUM ====================
            NdgCard {
                width: pg.cw; height: 256; title: "8-Band Live Spectrum (Hz)"
                note: "Sub · Bass · Punch · Low-Mid · Mid · Hi-Mid · Presence · Treble"

                Row {
                    x: 16; y: 6; spacing: 22
                    Repeater {
                        model: 8
                        Column {
                            width: Math.floor((pg.cw - 80 - 22 * 7) / 8)
                            spacing: 6
                            Item {
                                width: parent.width; height: 150
                                Rectangle { anchors.fill: parent; radius: 6; color: "#15171C"; border.color: "#262A33"; border.width: 1 }
                                // Live bar
                                Rectangle {
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                                    anchors.left: parent.left; anchors.leftMargin: 3
                                    anchors.right: parent.right; anchors.rightMargin: 3
                                    height: Math.max(2, Math.round((parent.height - 4) * Math.min(100, Math.max(0, pg.bands[index])) / 100))
                                    radius: 4
                                    color: index <= 2 ? "#5AA9F0" : (index <= 5 ? "#5BD17A" : "#E6B450")
                                }
                                // Peak hold dot
                                Rectangle {
                                    visible: pg.live && pg.peaks[index] > 2
                                    x: 3; width: parent.width - 6; height: 4; radius: 2
                                    y: Math.max(2, parent.height - 6 - Math.round((parent.height - 8) * Math.min(100, Math.max(0, pg.peaks[index])) / 100))
                                    color: "#F4F5F6"
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: "#B4B9BF"; font.family: "HKMC_FONT_B"; font.pixelSize: 16
                                text: pg.bandLabels[index]
                            }
                        }
                    }
                }
            }

            // ==================== ROW 3: HIDDEN SOUND SETTINGS SHORTCUT ====================
            NdgCard {
                width: pg.cw; height: 112; title: "Head-Unit EQ & Hidden Sound DSP"
                note: "Setup -> Sound -> Advanced"
                Item {
                    x: 0; y: 2; width: parent.width - 12; height: 48
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 0; color: "#F4F5F6"; font.family: "HKMC_FONT_R"; font.pixelSize: 20
                           text: "Show hidden Bass Boost (0x0b) & Live Dynamic (0x1f) in Setup -> Sound" }
                    NdgToggle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        on: pg.setting("SOUND_HIDDEN_UI", 0) === 1
                        busy: pg.pending === "SOUND_HIDDEN_UI"
                        onToggled: pg.pick("SOUND_HIDDEN_UI", pg.setting("SOUND_HIDDEN_UI", 0) === 1 ? 0 : 1)
                    }
                }
            }
        }
    }
    NdgScrollHint { flick: fl }
    NdgStatusFooter { x: 0; y: pg.height - 22; msg: pg.hub ? pg.hub.status() : "" }
}
