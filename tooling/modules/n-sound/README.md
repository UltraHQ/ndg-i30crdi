# N Sound: a virtual engine for the Inster (proof of concept)

Status: **heard on the car (Inster), Firing Order engines included.**
- `test_nsound.sh`: 90/90 (with the Firing Order engines, live and loops).
- `ndg_canrx` with the new `ap`/`brk` keys: `test_canrx.sh` 48/48, receive-only audit PASS.
- The full build assembles clean.
- The page renders with no QML errors in a Qt 6 offscreen mock (the shared VM was busy).
- Not tested: the car's audio path (does `main_mixer` mix over radio, Bluetooth and Android Auto?) and the page on the car's Qt 5.4.

Background and the firmware RE (why the head unit can only do *sound*): [`features/n-mode/README.md`](../../../features/n-mode/README.md).

## Firing Order engines

Twelve more engines come from [Firing Order](https://github.com/Meenic/firing-order) by Meenic (MIT licence): a program
that simulates each cylinder, valve and exhaust pipe 96,000 times a second, so the sound is a by-product of the physics.

Two ways to play one. The car always plays the **recorded loops**: the live simulation is **locked off** (its switch is
greyed out and a saved `NSOUND_FO_LIVE=1` is ignored), because it broke up on the Inster with Android Auto running. For
work on it, start `ndg_nsound` with env `NS_FO_LIVE=32` or `24`; everything about it below applies then.

**Live: the simulation runs on the car.** Measured on the build host (Xeon E3-1240 v5, 3.5 GHz), Firing Order at its own
96 kHz takes 12-24 % of one core per engine. The built-in synth takes 1.3 % of that core and about 10 % of one head-unit
core (the car's `sysmon.log`: 5 % of its two CPUs), so the head unit is roughly eight times slower: full rate would need
one to two whole cores of a two-core unit that also runs the cameras and the navigation. The cost is per simulation
step, so the rate is the lever:

| simulation rate | host core, 40 s demo drive, whole synth | estimated head-unit core | sound up to |
|---|---|---|---|
| 96 kHz (upstream) | 12-24 % (simulation alone) | 100-190 % | 20 kHz |
| 32 kHz | 4.2-8.2 % | 33-65 % | ~14 kHz |
| 24 kHz | 3.4-6.4 % | 27-51 % | ~11 kHz |

(lightest: the fours and the five; heaviest: the V12, V10s and V8s.) At both lower rates every engine stays stable over
its whole speed and throttle range, and its steady level is within a few dB of the 96 kHz one.

- `ndg_fo_live.cpp` is the glue: `build_nsound.sh` makes two copies of the fetched source with the simulation rate line
  set to 32 kHz and 24 kHz, compiles the glue against each (each copy in its own namespace) and links both into
  `ndg_nsound` (`-DNS_FO_LIVE`; `ndg_nsound live` says whether a binary has it). Without g++ or the source, `ndg_nsound`
  builds as before and plays the loops.
- N Sound keeps its own car. Every simulation step gets N Sound's engine speed, load as the throttle, and its shift /
  limiter cut as a spark cut (`Engine::hold()`). At rest (near idle, no load) the engine is released instead, so
  Firing Order's own idle governor runs it: a held engine with the throttle shut is coasting, not idling.
- The output is the mono mix the loops are recorded from, DC removed, levelled by the same law (level ^ 0.45, from the
  signal's own level over ~0.1 s), then brought to 48 kHz by a 16-tap windowed sinc.
- **Watchdog:** once a second the synth compares its CPU time with the wall clock. Over `NSOUND_FO_CPU` % (45) of a core
  for three seconds, or more than a tenth of each second lost for that long (the car's `sysmon.log` shows 80-100 % of
  both cores busy through an Android Auto drive, so the synth may not get its time; time lost in an earlier stall, or
  while aplay was not reading, does not count): 32 kHz → 24 kHz → the loops, for the rest of that run; straight to the
  loops when a quarter of the time or more is being lost, which 24 kHz cannot make up. **First car run (Inster,
  2026-12-27, both cores at 100 %, Developer tools on):** the V8, V10 and straight-six at 32 kHz got 20-31 % of a core,
  about half of what they needed: the sound broke up and fell 5 s behind in every 10. That build only looked at the
  45 % limit, so it never stepped down; this check is the fix. Expect the loops on this head unit while Android Auto
  runs (log: `Firing Order live: ...`; status JSON
  `"live":32|24|0`, `"cpu"`; the card shows both). A simulation that goes non-finite also falls back to the loops.
- The upstream MIT licence goes on the stick as `bin/ndg_nsound_fo.LICENSE.txt`, next to the binary that contains it.

**Loops: recorded at build time**, for Live simulation off or stepped down:

- `fetch_firing_order.sh` fetches `firing-order.cpp` at a pinned commit (SHA-256 checked). Nothing of it is in this
  repository.
- `ndg_fo_bake.cpp` (host, C++17) includes it with `FIRING_ORDER_NO_APP` and uses `Engine::hold()`, the hook Firing Order
  has for a program with its own car. Each engine is held at 14-22 speeds (idle to 3 % past the redline, 13 % apart) and
  four throttle positions (shut, 12 %, 40 %, full). At each point it records a loop of whole engine cycles (at least 3,
  at least 0.26 s), 24 kHz mono, its end folded into its start so the seam does not click. Loops are then turned within
  the cycle until neighbours line up: the sound takes a fixed time to come down the exhaust, so against the crank it
  arrives later at higher revs, and loops blended out of step would cancel part of the firing note. Levels follow
  Firing Order's own microphone law (level ^ 0.45).
- Output: `bin/ndg_nsound_fo.bin`, 12 MB, about 1 MB per engine. `ndg_nsound` reads one engine at a time from the stick
  when it is picked (`NS_FO`), and blends the four loops around the current speed and load, read at one shared position
  in the engine cycle.

**What is N Sound's own**, exactly as for the built-in engines: the virtual gearbox and paddles, shift cuts, the limiter,
lift-off and overrun crackle (one chance per firing; engines that do not pop in Firing Order, the V12 and the diesel, stay
quiet), the blow-off valve on turbo engines, start and wind-down, reverb, punch, brightness and the limiter. Gear speeds
are set per engine: first gear ends near 40 km/h, top gear at 150-210 km/h. The gearbox rules, written for an
850-6,900 rpm engine, are placed on each engine's own rev range (the Grand Prix V10 idles at 4,200 and revs to 18,500).

**What the loops cannot carry**, and the live simulation can: what happens over time in Firing Order: turbo lag,
flutter, the sound of a real spark cut. A steady speed repeats a 0.26-0.6 s loop. Neither uses Firing Order's own
gearbox, cold start or bangs: those stay N Sound's.

| | |
|---|---|
| Pick | N Sound page › **Firing Order engines**, or `NSOUND_PROFILE` = 100 + the engine's number in `firing-order --list`: 101 Muscle V8, 103 Flat-plane V8, 104 Exotic V10, 106 Grand Prix V10, 107 Air-cooled Flat-six, 108 Turbo Straight-six, 109 Rally Five-cylinder, 111 Boxer Four Turbo, 120 1.9 TDI, 122 2.0 TSI EA888, 124 4-Rotor Wankel, 125 Cosworth GMA V12 |
| Live or loops | Loops. Live is locked off without env `NS_FO_LIVE=24/32`; with it `NSOUND_FO_LIVE` (1 / 0) switches; `NSOUND_FO_CPU` (45) = the watchdog's limit, % of a core. Tests: env `NS_FO_LIVE=0/24/32`, `NS_FO_CPU` |
| Gate | None. Without a readable table the I5 turbo plays and the log says why |
| Another set | `ndg_fo_bake out.bin 1 5 13 ...` (any engine but the two with a propeller); also add the numbers to `NSOUND_PROFILE` in `MODULES.conf` and to `foEngines` on the page (test 9 checks the three agree) |
| A newer Firing Order | change the commit and the two SHA-256 values in `fetch_firing_order.sh`, then `FO_REBAKE=1 bash build_nsound.sh` |

Host checks, live (`test_nsound.sh` section 10, 17 tests): every engine renders the demo at 32 and at 24 kHz, sane and
within 2.5 dB of its loops; live is the default; the setting and the hub switch; the watchdog's two steps with the
sound carrying on.

Host checks, loops (`test_nsound.sh` section 9, 13 tests): every engine renders the demo at the built-in engines' loudness with
the gearbox working; renders are reproducible; a cut-off or scrambled table is refused without a crash; the gate; a live
pick. The built-in engines' output is byte-for-byte what it was before this was added. A 60 s full-throttle sweep through
the whole rev range shows no blending wobble: the level strays from its trend by 0.1-0.2 dB rms (Muscle V8, 2.0 TSI,
Cosworth V12), against 0.4 dB for the built-in I5. Rendering 40 s takes 0.46-0.51 s of CPU, against 0.54 s for the I5.

Not tested: how they sound. Nobody has listened to a render yet, in a car or out of it.

## v3 (late)
- **Audio over any source (approved by the maintainer; `dev/AGENTS.md`):** `NSOUND_MIX` 1 opens the car's **navigation overlay channel**, the one nav prompts use
  to speak over the radio, while N Sound plays. The call is MICOM `com.lge.car.micom.audio.SetAudioMixingCHChange(ay)` `[ch, 1]` to open and `[ch, 0]` to close.
  The layout was decoded from the AudioManager routing plugin: `asyncConnect`/`asyncDisconnect`; the source table puts `Navi` = 0x101 → channel 0x01 and
  `Android_Auto_Media_Mixing` = 0x140 → 0x40 (full table in `dev/tmp/ghidra_nsound/out/`).
  `bin/AppTestAgent` (source `ndg_audioch.c`) holds the channel. It re-sends the open every 5 s, because the AudioManager closes the nav channel
  after each real prompt, and it closes the channel on Stop, unplug or demo end. It can only send that one method for channels 0x01/0x40 with values 0/1, under
  a name on micommanager's allow-list that no car program uses. Output: `navi_mixer` (so the nav volume applies) for 1, `main_mixer` for 2.
  Page: "Audio" chips Sounds of Nature / Over any source / AA mix. **Not tried on the car yet:** does it dip the radio the way a nav prompt does?
- **Wind-down:** auto-stop and Stop now wind the engine down: revs fall, the last firings weaken unevenly, and the volume ramps over 1.3 s; then the reverb tail ends.
- **Reverb** `NSOUND_REVERB` 0 off / 1 Cabin (default) / 2 Room / 3 Hall (Freeverb-style, subtle; loudness recalibrated with it on).
- **Wakes on** creep torque > 5 Nm (D with the brake released) and on a brake press, as well as on movement, the pedal and the paddles.
  Explained from the car log: the drive replay showed no movement before the roll.
- Starts/stops are serialised (a lock; `pidof` instead of a `/proc` scan): two taps at once gave two engines and a replace took 20 s on-car.
- Tests 44/44; the script tests now run in a private `/tmp` (unshare) so they never touch other agents' files.

## v2 (evening, after the first on-car listen)
| On-car finding | Cause | Change |
|---|---|---|
| No sound in any mode at 100 %, even with the radio on; audible only with **Sounds of Nature** | the head unit only routes its own audio output to the amp while one of ITS media sources plays (FM radio isn't one) | **`NSOUND_SON=1` (default):** while N Sound runs, the Sounds of Nature tracks are bind-mounted over by a silent OGG (`bin/ndg_silence.ogg`, RAM-only, undone on stop/unplug). Pick **Media › Sounds of Nature**: the output is open and carries only the engine, scaled by the volume knob. Bluetooth / Android Auto music should also open it (the engine mixes over the music). VM-checked: the binds apply and come off cleanly |
| Engines sound "wave-generated", thin, buzzy, high-pitched | sharp click pulses through 3 band-pass resonators = near-pure harmonic stacks; loud whistles | smooth blowdown pulses with scatter and combustion noise; a delay-line **exhaust pipe** resonator; a muffler low-pass that opens with load; a +8 dB low shelf; firing-order "weight" and a half-order burble (V8, I5, V-twin); a 2nd-order crank tone (5+ cylinders). Turbo, intake and whine are cut way back. Energy below 150 Hz: I4 9 → 55 %, V-twin 66 → 77 %; centroid of the V12 779 → ~500 Hz |
| Revving at standstill needs inertia | the rpm jumped to the pedal | **`NSOUND_FLY`** 1 light / 2 medium / 3 heavy (time constants up 0.07/0.16/0.32 s, down 0.3/0.7/1.4 s). Page chips |
| Crackle didn't seem to do anything | lift-off needed > 60 % load (rare on the Inster); bangs were quiet | lift-off from > 35 % load above 2,300 rpm (also releasing a rev at standstill); overrun pops from 1,500 rpm; bangs louder and bassier (38-70 Hz boom + crack) |
| Engine stayed "off" from P → D and rolling, until the brake | not reproduced from the code; inputs unknown (no logs yet) | wakes on rolling (raw speed > 0.5 km/h), accelerator, **brake press** or a regen/paddle change; every event + a 10 s summary line (speed, pedal, brake, regen, rpm, state) now go to `nsound_*.log` on the stick |
| Switching engine is slow and flicks back | the page dropped its pick after 4 s while the save tap was still running; the synth waited for the saved file | the synth reads the hub's pick files directly (applies in ≤ 0.5 s); the page keeps the pick until the settings file confirms it (≤ 15 s) |

## What it is
The Inster's firmware has the petrol N cars' N Mode screens, but no engine-sound generator. Those sounds come from separate
sound units, and the e-shift feel comes from the drive controller. So the head unit synthesises the sound itself:
- **8 engines**, each built from scratch rather than from samples:
  - N 2.0T (inline-4 turbo)
  - V8 crossplane, with supercharger whine
  - Flat-6
  - I5 turbo
  - V12
  - 2-rotor rotary
  - 90° V-twin
  - Electric+: not an engine; a synth voice on the real motor speed
- **How a sound is made:** a virtual crank fires pulses in each layout's firing order and spacing. The pulses drive exhaust
  resonators, an rpm-and-load tone filter and an intake roar. On top: turbo whistle and blow-off on lift, or supercharger
  whine, and a starter whirr when the engine starts.
- **Virtual gearbox (DCT-like, 6-7 speeds):** road speed × gear ratio gives the rpm, with clutch slip at launch.
  - It upshifts at a point that depends on load, with an ignition cut, and a "bap" under hard load.
  - It holds the gear on the overrun.
  - It downshifts under braking with a rev-matched blip.
  - Kickdown, and a rev-limiter bounce.
- **Crackle:** pops and bangs on lift-off and on the overrun (regen torque), and after downshifts. Settings: Off / Mild / Wild.
- **Paddles:** a regen-level step up (left paddle) is a downshift; a step down (right paddle) is an upshift. After a paddle shift the gear
  is held for 6 s. Holding the left paddle (regen 1→2→3→4 in 200 ms steps) gives a triple downshift.
  - The head unit never sees the paddle press itself, only the regen level it sets (can1 0x202).
  - A paddle downshift that would over-rev is refused.
- **Auto stop:** after 20 s standing still (`NSOUND_IDLE_S`) the engine goes silent. It restarts with the starter sound when
  you press the accelerator or roll.
- **Sound only:** the car drives exactly as before. No CAN TX, no D-Bus/MICOM calls, no persistent writes. The exterior
  pedestrian sound (AVAS, its own ECU) is not touched.

![page](img/page_run_qt6mock.png)
*(Qt 6 offscreen render with a mock hub and status file; the car's fonts are HKMC_FONT_*.)*

![spectrograms](img/spectrogram_demo_and_drive.png)
*Top: N 2.0T demo. Middle: V8 demo. Bottom: N 2.0T on a real drive (g3, 395-465 s; the left paddle was held
at 32.5 s → 5→4→3→2). Harmonic stacks follow rpm; each shift is a sawtooth; the vertical lines are crackle.*

## Inputs (all receive-only, from ndg_canrx's fast feed `/tmp/.ndg_fast.json`, 100 ms)
| Input | Source | Used for |
|---|---|---|
| speed `spd` | can1 0x4F1 CLU11 | rpm = speed × virtual gear ratio |
| torque `p.tq` | can1 0x201 B3B4 ×0.1 Nm (signed) | load (`TQMAX` 140 Nm); negative = overrun (crackle amount) |
| accelerator `p.ap` (**new **) | can1 0x200 B4 raw, 0 … ~127 (`AP_FULL` 120) | throttle: leads torque, so revs react to the pedal |
| brake `p.brk` (**new **) | can1 0x394 TCS13 B6 bit 7 `DriverBraking` | braking downshifts (blips + bangs). Fallback: ESP12 long accel < −3 m/s² |
| regen level `p.rgl` | can1 0x202 B2>>4 (0-3, 4 = i-PEDAL; 15 / −1 ignored) | paddle shifts |

The pedal value only reached the head unit when actually moving off (drive: 84 stationary samples > 8, all at launches). So
**parked revving probably does nothing on the car**. The demo covers parked listening.

## How it plays
`87` stages `bin/ndg_nsound` to `/tmp/.ndg_nsound_bin/` (the stick is noexec) and runs this pipeline:
`ndg_nsound run | aplay -D main_mixer -t raw -f S16_LE -r 48000 -c 2 -B 80000 -F 20000`.
- `main_mixer` → `main_48k` is the **media dmix on hw:0,2** (`/etc/asound.conf`), shared with radio, Bluetooth and Android Auto.
- `NSOUND_DEV=1` uses `media_mixer` instead, through the vendor `lge_sv` media software volume. That is untested.
- Latency is about 0.1 s (feed) + 0.08 s (aplay) + 0.02 s (the pipe is shrunk to 4 KB).
- The synth paces itself in real time. It fades out on SIGTERM, when the feed stalls for more than 1.5 s ("no-data", silent), above
  `NSOUND_MAXKMH`, or when you pull the stick.
- **Loudness:** the output is soft-limited to about −3 dBFS × `NSOUND_VOL`. Each profile is calibrated, and the demo RMS is 0.085 ± 0.003 for all 8.
- **CPU:** a few Mflop/s. Static binary, 1.0 MB.

## Files
| File | What |
|---|---|
| `ndg_nsound.c` → `bin/ndg_nsound` | the synth. `run` (live), `demo [s]`, `tone [s]`, `render <trace.tsv\|demo> <out.wav> [profile]`, `list` |
| `n-sound/_nsound.sh` | shared start/stop: staging, one instance at a time, the aplay supervisor (in run mode it retries for ~90 s while the audio stack starts), the stick kill-switch, logs |
| `n-sound/start.sh` | follow the car (refuses on a car known not to be an Inster) |
| `n-sound/stop.sh` | fade out + stop |
| `n-sound/demo.sh` | 40 s parked demo: start-up, two revs, a full-throttle run through the gears, lift-off crackle, a held left paddle, braking downshifts, pull away |
| `n-sound/tone.sh` | soft chime once a second for up to 5 min (the audio-path test) |
| `../homescreen-pages/NdgNSound.qml` | hub page DRIVE › **N Sound**: tach + gear (amber while a paddle hold is on), load/overrun, the car's values, last event. Buttons: Start / Stop / Demo / Test tone. Settings: auto-start at plug, 8 engine chips, volume −/+, crackle Off/Mild/Wild, gearbox and paddle toggles |
| `trace_from_canlog.py` | `can_all.log` → 20 Hz input trace, decoded exactly as ndg_canrx does. Use it to render any recorded drive offline |
| `build_nsound.sh` | builds + audit (no socket/ioctl/exec/fork/dlopen) + runs `test_nsound.sh` |
| `ndg_fo_bake.cpp`, `fetch_firing_order.sh` → `bin/ndg_nsound_fo.bin` | the Firing Order engine tables, baked on the build host (see above) |
| `ndg_fo_live.cpp` → linked into `bin/ndg_nsound` | Firing Order itself at 32 / 24 kHz, for the live simulation (see above) |
| `test/drive_g3_395_465.tsv` | 70 s of the drive, including the held paddle |

Status files: `/tmp/.ndg_nsound.json` (synth, 5 Hz), `/tmp/.ndg_nsound_status` (supervisor line). The log is `logs/<time>/nsound/nsound_<time>.log`.

## Settings (`ndg-settings.conf`; the synth re-reads them every 1 s, so hub changes apply live)
| Key | Default | Hub | Meaning |
|---|---|---|---|
| `NSOUND_AUTO` | 0 | toggle | 1 = start at plug (`payload.sh` waits up to 120 s for mediamanager + the sound card) |
| `NSOUND_PROFILE` | 0 | 8 chips | 0 N 2.0T · 1 V8 · 2 Flat-6 · 3 I5 turbo · 4 V12 · 5 Rotary · 6 V-twin · 7 Electric+ |
| `NSOUND_VOL` | 50 | −/+ 10-100 | *before* the car's volume knob. Stretched above 50 %: 75 = the old 100 (see v3.4) |
| `NSOUND_POPS` | 1 | Off/Mild/Wild | crackle and bangs |
| `NSOUND_SHIFTS` | 1 | toggle | 0 = one long gear |
| `NSOUND_PADDLE` | 1 | toggle | 0 = the paddles only change regen |
| `NSOUND_IDLE_S` | 20 | – | auto stop after N s still; 0 = never |
| `NSOUND_MAXKMH` | 0 | – | fade out above this speed; 0 = no limit |
| `NSOUND_DEV` | 0 | – | 0 `main_mixer`, 1 `media_mixer` |

## Build / test (host)
```
bash tooling/modules/n-sound/build_nsound.sh            # bin/ndg_nsound + audit + 29 tests
python3 -I tooling/modules/n-sound/trace_from_canlog.py <can_all.log[.gz]> [t0_s] [t1_s] > t.tsv
tooling/bin/ndg_nsound render t.tsv out.wav 1           # any drive, any engine (NS_RENDER_LOG=file: rpm/gear/event log)
tooling/bin/ndg_nsound render demo out.wav 5            # the demo
```

## On-car test plan (parked first)
1. **Audio path** (5 min): Hub › N Sound › **Test tone**. Try it with the radio playing, Bluetooth music, Android Auto music, and
   media paused or off. Note when it is audible and whether the car's volume knob scales it. If it is silent with media paused, MICOM's amp
   may mute the SoC main channel; try `NSOUND_DEV=1`.
   The log `nsound/*.log` shows any aplay error.
2. **Demo**: tap Demo 40 s with each engine; set the volume.
3. **Drive** (`NSOUND_POPS=1`, volume low first): Start, then drive. Check the latency (pedal → sound), that the shift points feel right,
   paddle downshifts, braking downshifts and lift-off crackle. The drive's `can_all.log` can be re-rendered on the host for tuning.

## Open / next
- Unknown: does the HU duck or mute `main_mixer` during navigation prompts or calls? If not, add a duck on the AA/nav guidance
  state (we already see AA guidance via `aa_nav.so`) and on calls.
- Tuning after the first drive: `AP_FULL` (the accelerator scale is Low-Med confidence), shift points, overrun behaviour in
  i-PEDAL (strong regen = lots of crackle at `Mild`).
- Optional: show the virtual rpm and gear on the vendor N Mode screens (`HighPerformanceCar` shm bit, n-mode §5a). Display only;
  their engine gauges would still read zero.

## v3.4 (on-car 2026-12-21)
On-car: punch "completely destroys" Electric+; "100 % is still not loud enough, especially with punch off; 20-40 % more needed".
- **Electric+ never gets punch.** The high-pass removed its hover hum and root, and the saturator turned the chord pad into
  intermodulation. `NSOUND_PUNCH` now applies to the engines only.
- **More from the same ceiling; the volume range stays 10-100 %.** At 100 % the output was already at the digital ceiling
  (`main_mixer` has no gain stage after us; the demo measured −4 LKFS with punch 2, hotter than any music). It still sounded
  quiet because that ceiling was spent on what is not heard in the car. Two changes:
  - a high-pass at 50 Hz is always on, in front of the limiter. On its own this frees no measurable loudness: below 80 Hz was
    only about a quarter of the level, and a cut at 80 Hz took 3 dB off the idle for no gain at the top. Most of the level sits
    at 80-400 Hz, audible in a quiet car, covered by road noise.
  - the volume scale is stretched above 50 %: 50 = as before, 75 = the old 100, and from 75 to 100 the lows below 900 Hz are
    trimmed by up to 9 dB against everything above (the limiter gives that level to the mids). Electric+: 450 Hz, up to 12 dB.
  The first version also doubled the engines' saturator drive by 100 %. On the car (2026-12-22) that sounded distorted, and
  the render agrees: in the demo's loud passages the crest factor fell to 1.4 dB, close to a square wave (3.4 dB at the old
  100 %). The extra drive is off (`TOP_DRIVE` 0): 100 % has the saturation of the old 100 % (3.0 dB), only brighter.
  Host renders, demo, RMS, 100 % against 75 % (the old 100 %): N 2.0T +1.2 dB with punch 2, +1.4 dB with punch off;
  Electric+ +0.5 dB. Same peak. The output is at its ceiling: more loudness than this costs distortion.
  (A first version offered this as 110-150 %; the owner preferred 100 % to simply be the loudest.)

### v3.5: brightness (`NSOUND_BRIGHT` 0-3, default 0 = off; not yet heard on a car)

On-car 2026-12-22: at the ceiling and with punch, the engine was still no louder than music, and punch itself was liked. Level
by band on the demo (I5 turbo, punch 2, 75 % = the old 100 %), dBFS, against pink noise at -12 dBFS as a stand-in for music:

| | 80-400 Hz | 400-1500 Hz | 1.5-5 kHz | crest factor (loud passages) |
|---|---|---|---|---|
| music stand-in | -17.9 | -18.8 | -19.2 | |
| brightness 0 | -8.8 | -15.6 | -32.4 | 3.4 dB |
| 1 Low | -10.9 | -12.3 | -27.4 | 3.6 dB |
| 2 Medium | -11.3 | -12.4 | -24.5 | 3.8 dB |
| 3 High | -12.5 | -11.8 | -21.3 | 3.9 dB |

The level sat where door speakers and road noise hide it. A presence shelf in front of the limiter moves almost nothing
(+8 dB at 1.8 kHz gave +1 dB): the saturator after it is driven by the lows and flattens what rides on them. What works is
trimming the lows before the limiter (a high shelf, 12 dB above 400 Hz, 18 dB above 500 Hz at High) and, from Medium, opening
the muffler (x2.2) and top-end (x1.3) low-passes so there are firing harmonics to lift. Peak and saturator drive do not change.
Engines only; Electric+ ignores it.

## v3 (after the second on-car listen)
On-car: "100 % isn't nearly enough", "crackle doesn't seem to happen", Electric+ "a buzz hum", the engine start "feels disconnected",
"Over any source" only heard once Android Auto music played.
- **Loudness.** Replaying the drive: v2 averaged -26 dBFS (a tanh ceiling at -3 dBFS and a low gain). v3: 50 % = about twice the
  old 100 % (+5 dB on the demo, +13 dB on the real drive), a peak limiter (instant attack, 120 ms release) with a soft knee, ceiling
  ~-0.5 dBFS. 100 % = denser, not distorted.
- **Crackle.** It fired (167 pops in 260 s of the drive) but was inaudible: a 12 ms tick + a 38-70 Hz thump. Now a 2 kHz snap, a
  120-200 Hz pop body and a 70-100 Hz thump, more often; `NSOUND_POPS` 3 = race (also part-throttle upshifts); `NSOUND_LIFT` 0/1/2 =
  hard lifts only / normal / any lift.
- **Engine start** `NSOUND_START`: 0 instant (at the right revs), 1 quick catch (default; short flare from where it is, no starter),
  2 starter motor (v2).
- **Gear selector** `NSOUND_PRND` (default on): can1 0x200 B1 bits 3-5 (0 P, 5 D, 6 N, 7 R; checked over 24 h of recordings), in
  ndg_canrx's fast feed as `prnd` (0 D, 1 P, 2 R, 3 N). P/N = free revs, a clunk + rev dip on engaging D/R, a straight-cut whine in reverse, a gear change wakes it.
- **Electric+** rebuilt: a chord pad (root, fifth, octaves, a high third) of detuned pairs spread L/R, each on its own slow LFO; hover
  hum at rest; pitch glides with speed and bends up under thrust; a band-passed warp whoosh on acceleration; regen sparkle; always the
  big hall reverb (unless reverb is off).
- **Audio path:** `NSOUND_MIX` default 1 (over any source). Sounds of Nature is made silent in every mode, so with nothing playing
  Media › Sounds of Nature still opens the output. The listen-only capture `logs/*/hu_audio.log` (payload.sh, can-explorer) records the
  head unit's own `com.lge.car.micom.audio` calls, to learn what a nav prompt does to open the speakers with nothing playing.
- Page: the right column scrolls; new **Behaviour** card (start, auto off, crackle on, gear selector). Tests: test_nsound 49/49.
