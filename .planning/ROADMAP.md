# Roadmap: SoundTemple

## Overview

SoundTemple ships a permanent venue-installed kiosk that takes any system audio on a Mac mini, decomposes it across five frequency bands, and drives five amplified bass-shaker zones around an octagonal eight-person bed. Build proceeds in nine phases (0 through 8) along a critical path: lock down the kiosk (Phase 0), prove the 5-channel output contract (Phase 1), bring the captured stream in (Phase 2), turn it into haptic art via band-split DSP (Phase 3), make it observable through meters and an operator UI (Phase 4), wrap it in vibroacoustic safety (Phase 5), give the operator presets and a service door (Phase 6), light up the visual companion (Phase 7), then harden the whole system for a permanent install at The School (Phase 8). Phases 6 and 7 branch off Phase 4 and may run in parallel with Phase 5. The journey ends with a notarized `.app`, an installed Mac mini, calibrated transducers, and a soft-launch session before opening night.

## Phases

**Phase Numbering:**
- Integer phases (0, 1, 2, ...): Planned milestone work
- Decimal phases (e.g., 2.1): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

**Critical path:** 0 → 1 → 2 → 3 → 4 → 5 → 8. Phases 6 and 7 are parallelizable from the end of Phase 4.

**Hardware procurement gates:** Phase 0 (touch monitor + Mac mini), Phase 1 (MOTU UltraLite mk5 + amp + at least one transducer), Phase 5 (full set of 5 transducers + chosen continuous-power spec).

- [ ] **Phase 0: Project Skeleton & Kiosk Shell** - Locked-down macOS kiosk, signed/notarized empty app, folder discipline in place
- [ ] **Phase 1: Audio Output Path** - 5 distinct test tones reach physical outputs 1-5 of the bound MOTU and survive USB events
- [ ] **Phase 2: Capture Source** - Any system audio (file or ScreenCaptureKit) feeds the engine with sample-rate safety and DRM-silence detection
- [ ] **Phase 3: Band Split & Per-Zone Channels** - Captured stream is split via 4th-order Linkwitz-Riley crossovers into 5 zones with no render-thread allocations
- [ ] **Phase 4: Operator UI & Meters** - One-screen touch operator UI shows live per-zone meters, transport, and master/zone controls driven by the audio engine
- [ ] **Phase 5: Profiles, Limiters & Safety** - Audience profiles, per-zone peak+RMS limiters, contraindications gate, panic stop, and session-dose governor protect guests and transducers
- [ ] **Phase 6: Presets & Service Mode** - Operator can save/recall named presets; PIN-gated service mode hosts calibration, channel trims, interface picker, and log viewer
- [ ] **Phase 7: OSC Emission & Visual Companion** - 60 Hz OSC bundles drive a separate-process octagonal visualizer that degrades gracefully and cannot crash the audio app
- [ ] **Phase 8: Hardening & Install** - System survives USB yanks, sleep/wake, power cycles, heat, ground loops, and a four-hour stress test in the install rack

## Phase Details

### Phase 0: Project Skeleton & Kiosk Shell
**Goal**: A signed/notarized empty SoundTemple app boots automatically into a chrome-free, sleep-disabled, notification-suppressed kiosk on a Mac mini and survives a `kill -9` via LaunchAgent.
**Depends on**: Nothing (first phase)
**Requirements**: KSK-01, KSK-02, KSK-03, KSK-04, KSK-05, KSK-06, KSK-07, KSK-08
**Success Criteria** (what must be TRUE):
  1. Operator powers on the Mac mini and within 30 seconds the app fills the entire screen with no menu bar, Dock, notifications, or window chrome visible.
  2. Operator runs `kill -9` against the running app and within 30 seconds the LaunchAgent has restarted it back to the operator UI.
  3. While the app runs, the display does not sleep, the system does not sleep, the screen saver does not engage, and Do Not Disturb suppresses all banners.
  4. On startup, the app self-checks Screen Recording permission and either proceeds silently or surfaces a remediation card with a "Grant access" path.
  5. A rolling log file appears under `~/Library/Application Support/SoundTemple/Logs/` with size cap and rotation, and no internet connection is required for the app to launch.
**Plans**: 4 plans
- [ ] 00-01-PLAN.md — Xcode project skeleton + folder layout + SPM (swift-log) + entitlements + smoke test (KSK-08 prep)
- [ ] 00-02-PLAN.md — Kiosk shell: NSWindow presentationOptions + IOPMAssertion + Screen Recording self-check + splash (KSK-03, KSK-04, KSK-06)
- [ ] 00-03-PLAN.md — File logging + LaunchAgent plist + kiosk-defaults install scripts + install runbook (KSK-01, KSK-02, KSK-05, KSK-07)
- [ ] 00-04-PLAN.md — Build/sign/notarize/package pipeline + on-Mac-mini acceptance verification (KSK-01, KSK-02, KSK-08 — checkpoint)
**Hardware critical path**: Mac mini M-series + 27"+ touch monitor must be on hand by mid-phase for gesture validation. Apple Developer Program membership required for the notarized build that ships at phase end.

### Phase 1: Audio Output Path
**Goal**: A generated 5-tone test signal reaches physical outputs 1-5 of the bound MOTU UltraLite mk5 with the correct body-zone mapping, and the channel map self-heals across USB unplug/replug and sample-rate changes.
**Depends on**: Phase 0
**Requirements**: OUT-01, OUT-02, OUT-03, OUT-04
**Success Criteria** (what must be TRUE):
  1. With the MOTU plugged in, installer triggers the calibration harness and hears five distinct test tones from the five amp channels in the order Head=1, Heart=2, Belly=3, Root=4, Feet=5.
  2. Installer unplugs the MOTU USB cable mid-playback and re-plugs it; within 5 seconds the channel map is re-validated and re-applied, and the test tones return to the correct outputs without any tone routing to the wrong zone.
  3. With the MOTU disconnected, the bed is silent (no audio routes to the built-in Mac speaker) and the operator-facing surface indicates the interface is missing.
  4. The bound interface is identified by stable Core Audio device UID, so swapping in an identical MOTU unit does not silently re-bind to the wrong device.
**Plans**: TBD
**Hardware critical path**: MOTU UltraLite mk5 + at least one amp + one transducer required to verify before phase exit.

### Phase 2: Capture Source
**Goal**: The audio engine consumes either a local audio file or arbitrary system audio (Spotify, YouTube, Apple Music, browser) via ScreenCaptureKit, handles sample-rate mismatch without pitch shift, and surfaces DRM-induced silence within 2 seconds.
**Depends on**: Phase 1
**Requirements**: CAP-01, CAP-02, CAP-03, CAP-04, CAP-05
**Success Criteria** (what must be TRUE):
  1. Operator picks a local audio file via the file picker and hears it played out the bed.
  2. Operator starts a Spotify track on the Mac and hears it routed through the bed via ScreenCaptureKit, with no pitch shift even when the system output rate differs from the engine rate.
  3. Operator starts an Apple Music HLS track that returns DRM silence; within 2 seconds an operator-visible banner appears explaining the silence is DRM-induced and recommending a different source.
  4. Operator closes the lid (or otherwise sleeps the Mac) mid-session and on wake the captured stream resumes without requiring an app restart.
**Plans**: TBD

### Phase 3: Band Split & Per-Zone Channels
**Goal**: The captured stream is split into 5 zones via 4th-order Linkwitz-Riley crossovers at 90 / 220 / 700 / 2500 Hz, each zone has a 20 Hz protective high-pass and per-zone polarity flip available in service mode, and the render thread performs zero allocations under sustained UI tap-storm load.
**Depends on**: Phase 2
**Requirements**: DSP-01, DSP-02, DSP-03, DSP-04
**Success Criteria** (what must be TRUE):
  1. Operator plays a full-range track and the head transducer carries primarily content above 2500 Hz while the feet transducer carries primarily content below 90 Hz, verified by ear and by an offline-render spectral assertion test.
  2. With the engine running for 30 minutes against a UI tap-storm, no audible clicks or dropouts occur and the Audio Instruments trace shows zero `swift_retain`, `malloc`, or `objc_msgSend` calls inside the render block.
  3. Every zone has a visible 20 Hz protective high-pass applied (no sub-20 Hz energy reaches any transducer regardless of source).
  4. In service mode (Phase 6 gate; mechanism stubbed in Phase 3), an installer can flip the polarity of an individual zone and confirm the change takes effect on the next render pass without restarting the engine.
**Plans**: TBD

### Phase 4: Operator UI & Meters
**Goal**: The operator works from one screen showing the octagon stage on the left, five channel strips with live per-zone RMS+peak meters and body-zone labels on the right, master controls in a top bar, a pre-routing spectral display, transport controls, a session timer, and a one-touch panic stop reachable from any screen.
**Depends on**: Phase 3
**Requirements**: UI-01, UI-02, UI-03, UI-04, UI-05, UI-07, SES-02, SES-04
**Success Criteria** (what must be TRUE):
  1. Operator opens the app and sees a single screen with octagon stage, five labelled channel strips (Head/Heart/Belly/Root/Feet), and master controls in a top bar — no tabs, no scrolling, no hidden drawers required to run a session.
  2. While audio plays, every per-zone level meter updates at 60 Hz with both RMS and peak indicators visible, and the pre-band-split spectral distribution display shows the captured signal's energy across the 5 zone bands in real time.
  3. Operator can move the master fader to change overall level, move any per-zone fader to change that zone's level, and toggle mute on any zone — all reflected at the bed within one render quantum.
  4. Operator can start, pause, resume, and stop a session via explicit transport controls, and a visible session timer counts elapsed time during playback.
  5. Operator can hit a single-touch panic stop from any screen and the master fades to silence over 1.5 seconds without a hard cut.
**Plans**: TBD
**UI hint**: yes

### Phase 5: Profiles, Limiters & Safety
**Goal**: A guest cannot be exposed to unsafe levels — every zone is protected by a true-peak limiter at -3 dBFS plus an RMS limiter sized to the chosen transducer's continuous-power rating; the operator picks an audience profile (Sensitive/Standard/Intense) that sets per-zone gain ceilings; a contraindications card gates session start; a session-dose governor auto-fades the master if any zone runs hot too long in Sensitive; service mode caps absolute max loudness; sessions fade in over 2s and fade out over 3s; meters render the active limiter ceiling as a visible cap line.
**Depends on**: Phase 4
**Requirements**: SES-01, SES-03, SES-05, SAF-01, SAF-02, SAF-03, SAF-04, UI-06
**Success Criteria** (what must be TRUE):
  1. Before any audio plays, operator must pick one of three audience profiles (Sensitive / Standard / Intense) which sets per-zone gain ceilings — not a master scaler — and the chosen profile name is visible during the session.
  2. Before any audio plays, a contraindications card lists pacemaker, pregnancy first trimester, epilepsy, recent cardiac event, DVT, and gallstones, and the operator must confirm the card before the session can start.
  3. With deliberately clipped or 0 dBFS source content, the bed never exceeds -3 dBFS true-peak at any output and never exceeds the per-zone RMS ceiling sized to the transducer's continuous-power rating; each meter shows the active limiter ceiling as a visible line.
  4. With the Sensitive profile selected, if any zone runs above 85% of its RMS ceiling for more than 5 minutes, the master auto-fades by an audible amount and the event is logged.
  5. Service mode contains a max-loudness governor (install-tunable absolute ceiling) that cannot be exceeded from the operator UI, and every session start fades audio in over 2 seconds while every session end fades it out over 3 seconds with no jarring cuts.
**Plans**: TBD
**UI hint**: yes
**Hardware critical path**: Final transducer model selection (Dayton BST-1 / Earthquake / Clark) must be locked before phase exit so RMS ceilings can be sized to the unit's continuous-power spec. All five transducers must be installed for low-end interaction (feet+root sweep) check.
**Research flag**: This phase benefits from `/gsd-research-phase` at start — RMS limiter design tied to a specific transducer's continuous-power spec needs a small DSP design pass, and the vibroacoustic session-dose governor curve has thin literature for shared-bed group use.

### Phase 6: Presets & Service Mode
**Goal**: Operator can save the current state as a named preset, recall any preset behind a full-screen confirm sheet, see the active preset name persistently, and reach a PIN-gated service mode (5-second long-press of the brand mark + 4-digit PIN) hosting ChannelTrimEditor, InterfacePicker, LogViewer, ContraindicationsEditor, MaxLoudnessEditor, BandCrossoverEditor, calibration test signal per zone, install-time per-channel gain trim, and a "last calibrated >90 days ago" reminder.
**Depends on**: Phase 4 (parallelizable with Phase 5; Service Mode editors that touch safety must wait on Phase 5 contracts)
**Requirements**: PRE-01, PRE-02, PRE-03, PRE-04, PRE-05, CAL-01, CAL-02, CAL-03, CAL-04, CAL-05
**Success Criteria** (what must be TRUE):
  1. Operator saves the current state (profile, zone gains, source target, calibration values) as a named preset, then later recalls it; recall shows a full-screen confirm sheet ("Loading: NAME · Profile: SENSITIVE · Master: 75%") before applying, and the active preset name is visible in the persistent header throughout the session.
  2. Operator can rename and delete any preset, and presets persist as atomic JSON files under `~/Library/Application Support/SoundTemple/Presets/` that survive an app restart and a power cycle.
  3. Service mode is unreachable by accident — only a 5-second long-press of the brand mark followed by a correct 4-digit PIN opens it; service mode hosts ChannelTrimEditor, InterfacePicker, LogViewer, ContraindicationsEditor, MaxLoudnessEditor, BandCrossoverEditor, and a "last calibrated" date display.
  4. From service mode, installer enters calibration mode and a recognizable test signal plays through one zone at a time so wiring can be verified end-to-end, and a per-channel install-time gain trim (dB offset) can be edited and is persisted per-install.
  5. When the install was last calibrated more than 90 days ago, the operator UI shows a non-blocking reminder.
**Plans**: TBD
**UI hint**: yes

### Phase 7: OSC Emission & Visual Companion
**Goal**: The audio app emits 60 Hz OSC bundles to `udp://localhost:9000` containing per-zone RMS, peak, master gain, profile, and FFT magnitude; a separate visualizer process renders an octagonal body-down luminance gradient pulsing on per-zone RMS; if OSC stops for >2 seconds the visualizer drops to a calm baseline; a crash in the visualizer never affects audio playback.
**Depends on**: Phase 4 (parallelizable with Phases 5 and 6 — OSC schema is contractually defined as soon as MeterStore exists at Phase 4 end; visualizer is a separate process and can be built by a second engineer)
**Requirements**: VIS-01, VIS-02, VIS-03, VIS-04
**Success Criteria** (what must be TRUE):
  1. With the audio app running, the visualizer (separate process) renders an octagonal body-down luminance gradient on a second display, with each ring pulsing in brightness on its zone's RMS at 60 Hz.
  2. When the audio app stops emitting OSC for more than 2 seconds, the visualizer animates a calm baseline (no frozen frame, no error) and resumes pulsing as soon as OSC returns.
  3. Force-quitting the visualizer process does not stop or glitch audio playback at the bed; relaunching the visualizer reconnects without restarting the audio app.
  4. OSC bundles arrive on `udp://localhost:9000` (never `0.0.0.0`) and contain per-zone RMS, peak, master gain, profile name, and FFT magnitude blob — verified with a packet capture.
**Plans**: TBD
**UI hint**: yes
**Research flag**: This phase benefits from `/gsd-research-phase` at start — the visualizer rendering technology choice (Three.js webview vs. SwiftUI MetalKit vs. tiny separate Swift app) is not locked; the OSC schema is.

### Phase 8: Hardening & Install
**Goal**: The installation survives a permanent venue environment — USB cable yanks, sleep/wake, kernel panics, OS quirks, ground loops, HVAC, concealed-rack heat, and a Friday night with eight guests on the bed. The system passes a 4-hour stress test in the install rack with chip-temp logging, a sample-rate correctness check at the transducer (440 Hz reference plays at 440 Hz), and a soft-launch session with friends-of-team at least one week before public open.
**Depends on**: Phases 5, 6, 7 (this is the integration / verification gate before opening night)
**Requirements**: (No new v1 requirements — Phase 8 re-verifies KSK-01..08, OUT-01..04, CAP-01..05, DSP-01..04, SAF-01..04 under venue conditions and gates the install runbook)
**Success Criteria** (what must be TRUE):
  1. With deliberate cable yanks during playback, the HALWatcher recovery loop restores the 5-channel routing within 5 seconds and audio resumes; this is verified at least 10 times consecutively without loss of the channel map.
  2. The kiosk survives `kill -9` ten times and `sudo reboot` five times, returning to the operator UI within 30 seconds each time, with rolling logs intact and no orphaned processes.
  3. A 4-hour stress test in the actual install rack at The School completes with the Mac mini's chip temperature logged below thermal-throttle thresholds, no audio glitches under sustained load, and no ground-loop hum audible at the bed.
  4. An Instruments → Audio + Time Profiler audit shows zero `swift_retain` / `malloc` / `objc_msgSend` calls on the render thread under the production audio graph.
  5. A soft-launch session with friends-of-team runs end-to-end — boot, calibration, contraindications card, profile pick, full session, fade out, second session, panic stop, recovery — without the installer needing to intervene; the installer is on-site for the first three real public sessions.
**Plans**: TBD
**Hardware critical path**: Full install rack at The School (concealed enclosure, ventilation, AC circuit, ground reference, HVAC noise-floor measurement) must be in place by mid-phase.
**Research flag**: This phase benefits from `/gsd-research-phase` at start — install-runbook artifacts (rack ventilation spec, single-circuit AC, ground-lift DI requirements, Apple Configurator vs. LaunchAgent decision tree) are venue-specific.

## Progress

**Execution Order:**
Phases execute in numeric order along the critical path: 0 → 1 → 2 → 3 → 4 → 5 → 8. Phases 6 and 7 may run in parallel with Phase 5 (and with each other) once Phase 4 completes.

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 0. Project Skeleton & Kiosk Shell | 0/4 | Not started | - |
| 1. Audio Output Path | 0/TBD | Not started | - |
| 2. Capture Source | 0/TBD | Not started | - |
| 3. Band Split & Per-Zone Channels | 0/TBD | Not started | - |
| 4. Operator UI & Meters | 0/TBD | Not started | - |
| 5. Profiles, Limiters & Safety | 0/TBD | Not started | - |
| 6. Presets & Service Mode | 0/TBD | Not started | - |
| 7. OSC Emission & Visual Companion | 0/TBD | Not started | - |
| 8. Hardening & Install | 0/TBD | Not started | - |

---

*Roadmap created: 2026-04-27*
*Coverage: 51 / 51 v1 requirement IDs mapped (REQUIREMENTS.md text says "47" — actual ID count across all 10 categories is 51)*
