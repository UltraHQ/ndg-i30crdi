# NDG i30 — Gen5W Add-ons for Hyundai i30 1.6 CRDi 48V MHEV

> **Note:** Custom fork of upstream [NDG](https://github.com/cohaolain/ndg/releases) adapted for a **2021 Hyundai i30 1.6 CRDi 48V MHEV 7-DCT (`PDe PE`, `PDEAS.S5BLC.AEU`)** running Gen5W-L (`S5W_L`) software `260128`. Synced with upstream NDG (`v2026.12.31`+). Works on my car — no guarantees, use at your own risk.

- **100% RAM-only:** Runs from a USB stick via tmpfs, bind-mounts, and runtime patches. Reboot the head unit without the stick and everything is back to stock.
- **No proprietary files:** No vendor binaries, firmware, or vendor QML are shipped in this repository.
- **Not affiliated** with Hyundai, Kia, or LG.

## Quick Start

1. **Jailbreak required:** Needs a USB launcher on the head unit (**ERIS**, **SINON**, **SCOURGE**, or **usb2root** — check yours with the [Gen5W Quick Check](https://gen5w-check.jailbreak.guide/)).
2. **Build or download** `NDG-i30-<version>.zip` (see [Building from Source](#building-from-source)).
3. **Extract** the zip contents directly to the root of a FAT32 USB stick (`payload.sh` in the root).
4. **Plug in** while the head unit is running (or leave it plugged in at boot). Open **Settings → NDG ▶**.
5. **Uninstall:** Switch the car off and on without the USB stick. Nothing survives a reboot.

## Features (`i30` Build + Full `ndg` Build)

### Drive & Telemetry (Receive-Only C-CAN / M-CAN + UDS Diagnostics)
- **Engine / Oil Temp Dashboard (`DRIVE → Engine / Oil Temp`):**
  - Engine oil temperature with 4-minute warm-up graph and **90 °C Ready** status.
  - Coolant & fuel temperatures, VGT turbo boost (bar + session peak), smoothed RPM, net torque (Nm) and power (PS / kW).
  - Throttle pedal, brake cylinder pressure (bar), 7-DCT gear (`P/R/N/D1–7/S1–7`), speed, and G-force.
  - Diesel & electrical telemetry: **DPF status**, **glow plugs**, **Common-Rail diesel pressure** (actual/target bar), **fuel injection** (`mg/Hub` + `L/h` or `L/100 km`), 12 V battery, **12 V IBS live current (`A`) & charging power (`W`)**, alternator load, and TPMS tire pressures.
  - Smart **Turbo Cool-Down Timer** based on live oil temperature and recent boost load.
- **Vehicle Diagnostics & 48V Mild-Hybrid Monitor (`DATA → Diagnose`):**
  - On-demand UDS (`0x19 02`) / OBD-II DTC scanner & standstill-gated clearer across ECM, 7-DCT, 48V BMS, ABS/ESP, MDPS, Cluster, Airbag, Climate, BCM, IBU, and EPB.
  - Live **48V MHSG Starter-Generator Boost / Recuperation (`kW` & `A`)** center-zero gauge, 48V SoC/SoH/cell voltages/temperature (`0x7E4`), 7-DCT dual-clutch temperatures (`K1`/`K2`, `0x7E1`), and 1.6 CRDi DPF/EGT1–4 telemetry (`0x7E0`).
- **Factory Hyundai N-Mode Unlock + Live CRDi Bridge (`DRIVE → N Mode`):**
  - RAM-only unlock of Hyundai's built-in N-Mode UI (gauges, lap & 0–100 timer) + **2024 Facelift Track UI** toggle (`NMODE_TRACK_UI`).
  - **Live 1.6 CRDi Bridge** (`NMODE_CRDI_FEED`): feeds real C-CAN turbo boost, oil & coolant temp, PS/Nm, throttle, brake pressure, RPM, speed, **live G-force + colored history trail**, and 7-DCT gear directly into Hyundai's native N-Mode gauges.
- **ADAS Live Monitor (`DRIVE → ADAS`):** Live receive-only status for Smart Cruise (SCC), smoothed **lead-vehicle absolute & relative speed (`km/h`)**, distance/headway/TTC, Lane Keeping / Following (LKAS / LFA), FCA, steering torque/angle, and wheel speeds.
- **N Sound (`DRIVE → N Sound`):** Virtual engine sound (8 built-in profiles + 12 Firing Order engines) driven by live CAN speed, torque, pedal, brake, and gear over media audio.

### Gauge Cluster & Wireless Android Auto
- **Cluster Oil Temp & Android Auto Turn-by-Turn (`CLUSTER_OIL`, `AA_CLUSTER_TBT`):**
  - Displays live `Öl XX°C · H2O YY°C` on the instrument cluster navigation tab (`°C + Bar`, `Text only`, or `Off`).
  - Automatically hands over to **Android Auto / Google Maps turn-by-turn** guidance (arrows, roundabouts, lanes, street & destination names) while navigating, mutes factory `AppNavi` overwrites (`AA_NAVI_MUTE`), and returns to Oil Temp or clears cleanly when navigation ends.
- **Wireless Android Auto (`PHONE → Android Auto`):**
  - Uses the factory receiver and 80 MHz 802.11ac 5 GHz Wi-Fi hotspot (`i30AA`, `PROJ_AP_WIDE=1`, TCP/socket video tuning `AA_NET_TUNE=1`, EU UNII-1 CLM handling).
  - Custom DPI scaling (`120–320`), protocol version selector (`AA_NAV_MODE`: stock `1.5` / rich `1.6` / latest `6.2`), navigation priority (`AA_NAV_FOCUS`), and auto-reconnect.

### Material 3 UI, Audio, Notifications & Developer Tools
- **Modular Material 3 UI Redesigns (`TWEAKS → Material Redesigns`):**
  - **`MATERIAL_VOL`:** Top Material 3 Volume, Media, Radio/DAB & Alert OSD pills with semantic call green + phone handset icon during calls and AA/CarPlay media styling.
  - **`MATERIAL_UI`:** 0-risk ultra-early Boot Confirmation Greeting (6 time windows, weekend rule & randomized sublines), System Popups, Standby Clock & Right-Side Next-Track Split Card (Top Status Bar & Reverse Camera remain 100% stock).
  - **`MATERIAL_HOMEMAIN`:** Left Home Screen with Hero Clock, Date & live `Öl XX °C` chips, frosted glass media bar, and seamless map gradient.
  - **`MATERIAL_HOME` / `MATERIAL_CALL` / `MATERIAL_WIDGETS` / `MATERIAL_MEDIA`:** Individually toggleable Material 3 App Tiles & Setup Lists, Bluetooth Call UI, Split-Screen Widgets, and Media/Radio Player.
- **Dynamic Speed Volume (`SPEED_VOL`):** Adjusts real hardware media volume smoothly across `0–210 km/h` (3 curves + Off) while suppressing the bottom volume OSD popup on automatic steps.
- **Native Top-OSD Notification API & 90 °C Oil Warm Alert (`OIL_WARM_NOTIFY`, `ndg_notify`):** Sends native `AppOSDManager` top pop-ups from shell/Web UI and notifies automatically once engine oil reaches optimal `90 °C`.
- **Mac Dev & Debug Mode (`TWEAKS → Mac Dev & Debug Mode`):** Dedicated 5 GHz hotspot (`i30-Dev`, `http://10.10.0.1:8080`) with full live dashboard, remote root snippet executor, Top-OSD tester, and Wi-Fi ZIP OTA updater.
- **IPS LCD Burn-In Care (`TOOLS → LCD-Pflege`), 1-Tap Engineering/Dealer Mode, RAM Performance Boost (`PERF_BOOST`), Startup Auto-Confirm (`STARTUP_CONFIRM`), and Zero-USB-Write Logging (`USB_LOGGING=0`).**

## Module & Car Support Matrix

<!-- SUPPORT_TABLE:BEGIN -->
| Feature | What it does | Status on the Inster | Developer tool | Inster | Kona / Niro / Soul / Ioniq Electric (NEW GUI) | Ioniq 5 / Ioniq 6 / EV6 (ECO 3.0) | On an untested car |
|---|---|---|:-:|:-:|:-:|:-:|---|
| `core` | start-up script, settings, tap runner, reload / revert tools | ✅ works on the car |  | ✅ tested | 🟢 expected | 🟢 expected | start-up script, settings and tap runner: plain shell, nothing car-specific |
| `startup-confirm` | presses the start-up safety notice's Confirm as soon as the car enables it | 🧪 experimental: presses it on the Inster with the USB start; too late under usb2root |  | ✅ tested | 🟢 expected | 🟢 expected | the notice screen exists in every GUI tree; if the bind is late, the notice simply stays until you press it |
| `hub` | NDG tile in Settings + the hub (Tweaks, Tools, Info) | ✅ works on the car |  | ✅ tested | 🟢 expected | 🟢 expected | the Settings tile is injected into the GUI tree the car runs, at every plug; on ECO 3.0 (E-GMP) the tile goes into the ECO 3.0 Settings grid (reported working on an EV6, ultragain): no tile = nothing changed |
| `can-rx` | receive-only CAN decoder for the dash pages (Inster EV + i30 1.6 CRDi / ICE decodes) | ✅ drive-confirmed |  | ✅ tested | 🟢 expected | 🟢 expected | receive-only; it detects the CAN family (2D / 3D-Low / 3D-High) itself and decodes both M-CAN (can0) and C-CAN (can1) |
| `dash` | dash pages: Battery, Speed, ADAS, Climate (Inster decodes; on other cars shown behind an "untested" warning) | ✅ drive-confirmed (Battery, Speed, Climate); ADAS partly decoded |  | ✅ tested | 🟡 untested (opt-in) | 🟡 untested (opt-in) | decoded with the vendor's own decoders for the car's CAN family (2D, 3D-Low, 3D-High); only the Inster's are confirmed on a car, so values may be blank or wrong (display only, nothing is sent). No charge-curve reference for other cars |
| `adas` | ADAS live monitor: Smart Cruise (SCC), Lane Keeping (LKAS), traffic signs (TSR), FCA, steering torque/angle and wheel speeds (receive-only C-CAN) | ✅ drive-confirmed |  | ✅ tested | ✅ tested | 🟡 untested (opt-in) | receive-only: reads live C-CAN ADAS frames (0x420/0x421/0x340/0x53E/0x38D/0x251/0x2B0/0x220/0x4F1/0x386) from ndg_canrx |
| `n-sound` | N Sound: a virtual engine sound (8 engines, plus 12 from Firing Order with Untested features) that follows speed, torque, pedal, brake and the regen paddles, through the media audio | 🧪 heard on the car; ICE C-CAN throttle/torque/PRND wired for i30 1.6 CRDi; the "over any source" audio mode is unverified |  | ✅ tested | ✅ tested | 🟡 untested (opt-in) | follows Inster EV and i30 ICE C-CAN decodes (speed, throttle, torque, brake, gear selector); demo and test tone work anywhere |
| `android-auto` | wireless Android Auto via the car's own receiver, display size (DPI), navigation priority (car navigation vs Android Auto), re-arm + restart projection, Android Auto page | ✅ wireless Android Auto works on the car (phone connected ~100 s after start-up; the fast start aims at ~60 s, not yet timed with a phone) |  | ✅ tested | 🟢 expected | 🟢 expected | live patches inside the vendor's Android Auto app (RAM only) check every landmark of the 260128 binaries before patching (260319: same landmarks). When the build is not in the table (e.g. 240710, whose start-up landmarks differ), the helper now falls back on its own to a run-time-derived GENERIC path (wireless start only) instead of refusing - automatic, no opt-in; it can only improve the chances of connecting |
| `ev-model` | EV range + charging model for Google Maps (per-car data in ev-model/cars.json, one variant per battery size; charging curves: Inster 49 / 42 kWh) | ✅ on the Inster the phone is told the car has an EV model (sensor 23 advertised); Maps' arrival battery % confirmed on an Ioniq 5 (fw 240710, cheesedasher) |  | ✅ tested | 🟡 untested (opt-in) | 🟡 untested (opt-in) | battery size from your setting, else the car's own BMS message when we can read it, else its ev-model/cars.json default variant (EV6 LR: 74 kWh, community data), else the Inster's 49 kWh; the size picks the variant. A charging curve is sent only for variants that have one in cars.json (now: the Inster 49 kWh, and 42 kWh as an unverified estimate); elsewhere Maps shows charge time as unknown. Mass and consumption are the Inster's estimates unless cars.json has the car's |
| `aa-cluster-tbt` | CAN TX: Android Auto turn-by-turn on the cluster + live Oil Temp on cluster + Google Maps -> battery preconditioning | ✅ driven on the Inster: arrows, distances, bar and street names; 2D cluster protocol verified on-car on Hyundai i30 (PD, 260128) + live Oil Temp on cluster (CLUSTER_OIL). 3D-High: driven on an IONIQ 6 (fw 260319, Oldcustard); route / turns shown on an EV6 (fw 260128, ultragain) |  | ✅ tested | 🟡 untested (opt-in) | 🟢 expected | CAN transmit of the cluster / preconditioning frames. Hyundai i30 (PD): verified on-car (hu_can_tx.log 0x115/0x123/0x1E7/0x49B/0x4E1). Other 2D and 3D-Low cars: the same messages as the Inster (AppNavi uses one set for both), untested, opt-in. 3D-High (E-GMP): on by default - the frames are translated to the IDs and layouts the head unit's own navigation uses there (0x4CC, 0x640, 0x4E8, TP 0x6E7, 0x0C7, 0x4ED), matched to an IONIQ 6's own navigation frames (route state, lanes, TBT card, destination; Oldcustard) and driven on an IONIQ 6 (fw 260319) and an EV6 (fw 260128, ultragain #4). Only the manual CAN transmit test page (can-tx) still asks for TRY_UNTESTED=1 + TRY_3D_CAN=1 |
| `precond` | Battery preconditioning: tells the car a fast charger is ahead (as its own navigation does) and counts down, so the battery warms for fast charging (Inster) | ✅ works on the car (battery armed in ~7 s, heater ~1 min later) |  | ✅ tested | 🟡 untested (opt-in) | 🟢 expected | CAN transmit, the head unit's own navigation preconditioning messages (Inster 0x227/0x558). Other 2D/3D-Low cars: same messages, untested, opt-in (they may not warm the battery; thresholds and charge curve are the Inster's). 3D-High (E-GMP): on by default - translated to 0x0C7/0x4ED as the head unit's own navigation sends them there (and as Fidel10/WiCAN start conditioning on an Ioniq 5); on an EV6 (fw 260128, ultragain #4) it started the 5 kW battery heater and the cluster's conditioning icon; untested on Ioniq 5/6. NDG sends only the distance, minutes and connector; the car decides whether to warm |
| `can-tx` | approved CAN transmit (allowlist, interlocks, logging) + CAN TX test page | ✅ hand tests on the car (parked) | 🔧 Debug | ✅ tested | 🟡 untested (opt-in) | 🧪 theory (2 opt-ins) | CAN transmit test page: untested on other 2D/3D-Low cars; on 3D-High the frames are translated (theory; owner-tested on an IONIQ 6 and an EV6) and the parked check is the four wheel speeds (can0 0x0A2, all under 5 km/h); on other 2D/3D-Low cars the parked check reads the Inster's speed/brake messages, so it may refuse |
| `can-explorer` | CAN Explorer page, recording pause/resume, HU CAN-TX eavesdrop log | ✅ works on the car |  | ✅ tested | 🟢 expected | 🟢 expected | receive-only; the labels are the Inster's best guesses |
| `power-widget` | live kW graph in the Compass split-screen slot (dev) | 🧪 developer widget | 🔧 Debug | ✅ tested | 🟡 untested (opt-in) | 🔒 locked (3D CAN) | binds the NEW GUI Compass split-screen widget; ECO 3.0 cars have a different widget file |
| `screen` | screen video + snapshots to the stick | 🧪 VM-tested; on-car pending | 🔧 Debug | ✅ tested | 🟢 expected | 🟢 expected | vendor screenshooter + a weston frame hook; same on every car |
| `recon` | heavy recon (tap), telemetry check (on demand) + Telemetry page | ✅ works on the car | 🔧 Debug | ✅ tested | 🟢 expected | 🟢 expected | read-only scans of logs and system state |
| `syslog` | start-up system log capture for bug reports: vendor app restarts and crashes, dmesg, the car's DLT log, crash files (read-only) | 🧪 new; not yet run on the car |  | ✅ tested | 🟢 expected | 🟢 expected | read-only: /proc, dmesg and the car's own log files; nothing car-specific |
| `sinon-entry` | hide/show the SINON row in Software Information (persistent, allowed) | 📐 built; persistent change (the original is saved on the stick) |  | ✅ tested | 🟢 expected | 🟢 expected | edits the Software Information screen in every GUI tree; only useful where SINON is installed |
| `ssh` | home Wi-Fi + SSH (needs ndg-private.conf on the stick) + Wi-Fi/SSH page; Wi-Fi switch (home client <-> projection hotspot, no reboot) and the experimental second link (SSH while Android Auto runs) | ✅ works on the car | 🔧 Debug | ✅ tested | 🟢 expected | 🟢 expected | Wi-Fi client + dropbear; cars without UNECE run the vendor Wi-Fi daemon, which is paused while it runs |
| `pcap` | Wi-Fi packet capture to the stick (with ssh) | ✅ works on the car | 🔧 Debug | ✅ tested | 🟢 expected | 🟢 expected | tcpdump on the Wi-Fi link |
| `user-scripts` | Payloads page: the user's own scripts from payloads/ on the stick, run on demand | ✅ works |  | ✅ tested | ✅ tested | ✅ tested | your own scripts: whatever they do |
| `devdocs` | developer docs on the stick | – | 🔧 Debug | ✅ tested | ✅ tested | ✅ tested | documentation only |
| `profile` | Vehicle-settings profile, applied on command (Profile page › Apply now; never automatically): Driver Attention Warning, Speed-limit warning, each Leave/Off/On. Shown only with Untested features on | 🧪 exploratory, not tried on any car; the static RE layout for Driver Attention Warning is contradicted by a capture | 🧪 Untested | 🟡 untested (opt-in) | 🟡 untested (opt-in) | 🟡 untested (opt-in) | exploratory, not tried on any car: reads the DAW setting off the bus (receive-only) + saves your profile. Turning DAW / speed-limit warning OFF needs a vendor USM write (new IDs 0x065/0x06B) that is GATED OFF pending maintainer approval + a vendor-toggle capture: the page saves the choice and logs what it would send, but nothing is sent to the vehicle on any car yet |
| `carplay` | wireless CarPlay via the factory receiver and shared projection hotspot | 🧪 untested on a car (off by default; shown only with Untested features on) | 🧪 Untested | 🟢 expected | 🟢 expected | 🟢 expected | experimental; requires Wi-Fi and the validated vbtd-51 firmware fingerprint |
| `ice-dash` | ICE / 1.6 CRDi Engine & Oil Temp dashboard: engine oil temp (+ 4-min warm-up curve), coolant/fuel/DCT temps, VGT turbo boost, RPM, torque/power, pedals, speed/G-force, DPF, 12 V / alternator and TPMS tire pressures | 📐 firmware-exact 260128 + C-CAN decodes; host-replay verified for Hyundai i30 1.6 CRDi |  | 🟢 expected | 🟢 expected | 🟡 untested (opt-in) | receive-only: reads both vendor 2D M-CAN gateway frames (0x15E/0x15F/0x1D1/0x19F/0x1DF) and 10 Hz C-CAN powertrain frames (EMS11 0x316, EMS12 0x329, EMS14 0x545, EMS16 0x260, EMS19 0x492, TCU11/12 0x111/0x112, ESP12 0x220, TPMS11 0x593); EVs have no EMS frames so engine fields stay blank |
| `diag` | Vehicle Diagnostics (UDS / OBD-II DTC scanner & clearer over C-CAN can1 for ECM, 7-DCT, ABS/ESP, MDPS, Cluster, Airbag, Climate, BCM, IBU, EPB) | 📐 UDS/ISO-TP unit-tested; ECU IDs verified from 260128 TmsVcrmApp |  | 🟢 expected | 🟢 expected | 🟢 expected | on-demand ISO-TP UDS 0x19 02 / OBD-II Mode 03 scan and standstill-gated 0x14 FF FF FF clear over can1 (same ECU IDs as Hyundai TmsVcrmApp) |
| `n-mode` | Factory N-Mode Unlock (RAM-only): enables Hyundai's built-in 212-file ICE N-Mode UI (gauges, G-force, lap & 0-100 timer) via MICOM_STATUS_MESSAGE HighPerformanceCar bit + direct screen shortcuts | 📐 verified against 260128 AppHomeScreen & AppOSDManager binaries; SysV SHM unit-tested |  | ✅ tested | 🟢 expected | 🔒 locked (3D CAN) | sets HighPerformanceCar (byte 0x21 bit 3) in MICOM_STATUS_MESSAGE SysV shared memory and reloads AppHomeScreen (RAM-only, /app and /rw_data untouched); locked on ECO 3.0 (-gui:3) cars because the firmware ships N Mode QML only in NEW GUI (-gui:1) |
<!-- SUPPORT_TABLE:END -->

## Building from Source

Requires Python 3 and `busybox` (the bundled `tooling/bin/ndg_busybox` works on x86-64 Linux):

```bash
mkdir -p /tmp/bb && ln -sf "$PWD/tooling/bin/ndg_busybox" /tmp/bb/busybox
PATH="/tmp/bb:$PATH" python3 tooling/builds/ndgbuild.py zips dist
```

This builds `dist/NDG-i30-<version>.zip` (plus the full `NDG` and `NDG-Ceed` archives) and runs syntax, awk, QML, checksum, trace, and privacy checks.

## Credits & Licence

This project stands on the shoulders of the upstream **NDG** project ([upstream releases](https://github.com/cohaolain/ndg/releases)) and several open-source Gen5W reverse-engineering efforts. The links below are attribution and research references, not endorsements or claims of affiliation.

### Launchers and related tools

- [SINON](https://gitlab.com/lu.cy/sinon) — launcher and payload ideas (lu.cy).
- [ERIS](https://gitlab.com/lu.cy/eris) — legacy-updater launcher, SINON's sister project; runs `payload.sh` directly (lu.cy).
- [SCOURGE](https://github.com/nickles-lee/hkg_SCOURGE) — launcher and platform tooling (nickles-lee).
- [usb2root](https://github.com/CloudPapi/gen5w-s5w_l-usb2root) — USB workflow reference (CloudPapi).

### Gen5W research and protocol references

- [gen5w_l-s5w_l](https://github.com/MurzzZ/gen5w_l-s5w_l) — native wireless Android Auto research (MurzzZ).
- [ioniq5-gen5w-car-tweaks](https://github.com/Fidel10/ioniq5-gen5w-car-tweaks) — transport and EV-data research (Fidel10).
- [addioCable-HyundaiCarplay](https://github.com/LocalPaperAI/addioCable-HyundaiCarplay) — wireless CarPlay on Gen5W, the base of the CarPlay bridge, and 3D-High cluster encoder references (LocalPaperAI).
- [egmp-aa-ev-feat](https://github.com/willemcvu/egmp-aa-ev-feat) — Android Auto EV-data approach and preconditioning measurements (willemcvu).
- [ioniq-5-Reverse-Engineering](https://github.com/JaredReabow/ioniq-5-Reverse-Engineering) — VM and reverse-engineering tooling (JaredReabow).
- [opendbc](https://github.com/commaai/opendbc) — public CAN signal references (commaai).
- [HMG-API](https://github.com/Open-HMG/HMG-API) — Android Auto EV-model research (Open-HMG).

### CarPlay bridge (`iap2bt`) & Firing Order (`ndg_nsound`)

- **Based on LIVI by Lasse Heitgres (https://github.com/f-io/LIVI)** — GPL-3.0-or-later; the iAP2 / CarPlay stack.
- The ioniq5-mods iap2-bridge share (GPL-3.0-or-later), as vendored in addioCable-HyundaiCarplay (at `32c17d7`), and `libcpaac.so` (`tooling/modules/carplay/cpaac/`) with [Opus](https://opus-codec.org/) 1.6.1 (BSD).
- Firing Order engine profiles (`tooling/bin/ndg_nsound_fo.LICENSE.txt`).

### Upstream Contributors

- **Oldcustard**, **beckershoff**, **gschuurman**, **ultragain**, **cheesedasher**, **Sobuno**, and **LocalPaperAI** for upstream Gen5W testing, 3D-High cluster/preconditioning verification, `navi_mute`, hotspot hardening, and firmware compatibility reports.

### Bundled third-party components

The bundled [BusyBox](third_party/), Dropbear, and tcpdump/libpcap components retain their upstream licences under [`third_party/`](third_party/). Every stick carries `LICENSES/` (`GPL-3.0`, `GPL-2.0`, and `NOTICE.txt`).

## Licence

NDG source is licensed under the [GNU General Public License, version 3 or later](LICENSE.md). Third-party components retain their own licences as described above.
