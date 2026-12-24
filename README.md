# NDG i30 — Gen5W Add-ons for Hyundai i30 1.6 CRDi

> **Note:** 100% vibe-coded fork of upstream NDG adapted for a **2021 Hyundai i30 1.6 CRDi 7-DCT (`PDe PE`, `PDEAS.S5BLC.AEU`)** running Gen5W-L (`S5W_L`) software `260128`. Works on my car — no guarantees, use at your own risk.

- **100% RAM-only:** Runs from a USB stick via tmpfs, bind-mounts, and runtime patches. Reboot the head unit without the stick and everything is back to stock.
- **No proprietary files:** No vendor binaries, firmware, or vendor QML are shipped in this repository.
- **Not affiliated** with Hyundai, Kia, or LG.

## Quick Start

1. **Jailbreak required:** Needs a USB launcher on the head unit (**ERIS**, **SINON**, **SCOURGE**, or **usb2root**).
2. **Build or download** `NDG-i30-<version>.zip` (see [Building from Source](#building-from-source)).
3. **Extract** the zip contents directly to the root of a FAT32 USB stick (`payload.sh` in the root).
4. **Plug in** while the head unit is running (or at boot). Open **Settings → Admin ▶** (or press the physical **MEDIA** button).
5. **Uninstall:** Unplug the USB stick and reboot the head unit.

## Features (`i30` Build)

### Drive & Telemetry (Receive-Only C-CAN / M-CAN)
- **Engine / Oil Temp Dashboard (`DRIVE → Engine / Oil Temp`):**
  - Engine oil temperature with 4-minute warm-up graph and **90 °C Ready** status.
  - Coolant & fuel temperatures, VGT turbo boost (bar + session peak), RPM, net torque (Nm) and power (PS / kW).
  - Throttle pedal, brake cylinder pressure (bar), 7-DCT gear (`P/R/N/D1–7/S1–7`), speed, and G-force.
  - Diesel & electrical telemetry: **DPF status**, **glow plugs**, **Common-Rail diesel pressure** (actual/target bar), **fuel injection** (`mg/Hub` + `L/h` or `L/100 km`), 12 V battery, **12 V IBS live current (`A`) & charging power (`W`)**, and alternator load.
  - Smart **Turbo Cool-Down Timer** based on live oil temperature and recent boost load.
- **Factory Hyundai N-Mode Unlock + Live CRDi Bridge (`DRIVE → N Mode`):**
  - RAM-only unlock of Hyundai's built-in N-Mode UI (gauges, lap & 0–100 timer).
  - **2024 Facelift Track / Racing UI** toggle (`NMODE_TRACK_UI`).
  - **Live 1.6 CRDi Bridge** (`NMODE_CRDI_FEED`): feeds real C-CAN turbo boost, oil & coolant temp, PS/Nm, throttle, brake pressure, RPM, speed, **live G-force + colored history trail**, and 7-DCT gear (`D1–7` / `S1–7`) directly into Hyundai's native N-Mode gauges and graphs.
- **ADAS Live Monitor (`DRIVE → ADAS`):** Live receive-only status for Smart Cruise (SCC), Lane Keeping / Following (LKAS / LFA), steering torque/angle, and wheel speeds.
- **N Sound (`DRIVE → N Sound`):** Virtual engine sound (8 profiles) driven by live CAN speed, torque, pedal, and brake over media audio.

### Gauge Cluster & Android Auto
- **Cluster Oil Temp & Android Auto Turn-by-Turn:**
  - Displays live `Öl XX°C · H2O YY°C` on the instrument cluster navigation tab (`°C + Bar`, `Text only`, or `Off`).
  - Automatically hands over to **Android Auto / Google Maps turn-by-turn** guidance while navigating and cleanly clears the cluster when navigation stops.
- **Wireless Android Auto (`PHONE → Android Auto`):**
  - Uses the factory receiver and head-unit Wi-Fi hotspot (`i30AA`, powers down automatically during ignition-off standby).
  - Custom DPI / display scaling, navigation audio focus priority, and automatic projection reconnect.

### Controls, Tweaks & Tools
- **Physical Button Remap (`HARDKEY_REMAP`):**
  - `MEDIA` → toggles the **Admin** menu (NDG Hub) from any screen.
  - `NAV` → opens **Factory N-Mode** directly.
  - Includes a live keycode diagnostic (`last key: fp/swrc XX YY`) on the Tweaks card.
- **Short-Press Voice → Gemini (`GEMINI_SHORT_VR`):** Maps a single short press of the steering-wheel Voice button to Android Auto / Gemini instead of the factory voice assistant.
- **Start-up Safety Notice Auto-Confirm (`STARTUP_CONFIRM`):** Automatically dismisses the boot disclaimer as soon as Confirm becomes active.
- **Instant UI (`INSTANT_UI`):** Removes Hyundai's 150–400 ms slide/fade menu transitions and touch-input lock during animations.
- **RAM Performance Boost & Safe Debloat (`PERF_BOOST`):** Prioritizes `weston` (`nice -8`), `AppHomeScreen` and `AppProjection` (`nice -5`), upgrades `powersave` CPU governor, keeps QML/icons in RAM cache, and throttles unused background services (CarPlay, offline `AppSDS`, `AppVH`, `MOFManager`, DLT, media scanners) to `nice +19` / idle I/O. Watchdog- and Bluelink-safe.
- **1-Tap Engineering & Dealer Mode (`TOOLS → Hidden system menus`):** Opens **Full Engineering Mode** or **Dealer Mode** without the 8-digit rotating PIN and unlocks hidden non-SOP developer pages (Mic/ECNR dB gains, DTC fault codes, SoC temperature, Wi-Fi debug).
- **Zero-USB-Write Logging (`USB_LOGGING=0`):** Routes all logs (including `CANTX_*.log`) into a 4 MB RAM tmpfs so the USB stick never fills up. CAN recording is off by default on `i30` and can be started on demand in **CAN Explorer**.
- **User Payloads (`TOOLS → Payloads`):** Run custom shell scripts from `payloads/` on the USB stick on demand.

## Key Settings (`ndg-settings.conf` / Hub UI)

| Key | Default | Description |
|---|---|---|
| `NMODE_AUTO` | `0` | `1` = unlock Factory N-Mode automatically at boot/plug |
| `NMODE_TRACK_UI` | `0` | `1` = enable 2024 Facelift Track / Racing N-Mode layout |
| `NMODE_CRDI_FEED` | `1` | `1` = feed live 1.6 CRDi C-CAN data into Factory N-Mode |
| `HARDKEY_REMAP` | `1` | `1` = `MEDIA` → Admin menu, `NAV` → Factory N-Mode |
| `GEMINI_SHORT_VR` | `1` | `1` = short-press steering Voice button → Android Auto / Gemini |
| `INSTANT_UI` | `1` | `1` = 0 ms menu/popup transitions & no touch lock during animations |
| `PERF_BOOST` | `1` | `1` = compositor/UI boost, CPU governor & safe background debloat |
| `STARTUP_CONFIRM` | `1` | `1` = auto-press boot safety notice Confirm |
| `USB_LOGGING` | `1` | `0` = RAM-only logging (no log files written to USB) |
| `CAN_RECORD` | `0` | `1` = record all CAN frames to USB from plug (off by default on `i30`) |

## Building from Source

Requires Python 3 and `busybox` (the bundled `tooling/bin/ndg_busybox` works on x86-64 Linux):

```bash
mkdir -p /tmp/bb && ln -sf "$PWD/tooling/bin/ndg_busybox" /tmp/bb/busybox
PATH="/tmp/bb:$PATH" python3 tooling/builds/ndgbuild.py zips dist
```

This builds `dist/NDG-i30-<version>.zip` (plus the full `NDG` and `NDG-Ceed` archives) and runs syntax, checksum, and privacy checks.

## Credits & Licence

Based on the upstream **NDG** Gen5W project ([upstream releases](https://github.com/cohaolain/ndg/releases)). See [`tooling/licenses/`](tooling/licenses/) for licences (`GPL-3.0`, `GPL-2.0`, `NOTICE.txt`).
