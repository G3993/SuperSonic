# Project Research Summary

**Project:** SoundTemple
**Domain:** Permanent macOS-native multi-channel haptic sound-bed installation (5-channel transducer kiosk for The School, Greenpoint, Brooklyn)
**Researched:** 2026-04-25
**Confidence:** HIGH

## Executive Summary

SoundTemple is a permanent venue-installed kiosk that captures any system audio on a Mac mini, decomposes it into five frequency bands, and drives five amplified bass-shaker zones around an octagonal eight-person bed. It sits at the intersection of vibroacoustic therapy, sound-bath facilitation, DJ live performance, and AV control kiosks — borrowing the operator-mediated single-room model from the last and the body-zone safety story from the first. The novel space it owns is *group + shared + system-audio + operator-mediated*; no competitor occupies all four.

The recommended build is unambiguous and locks the v1 stack: **Swift + AVAudioEngine + ScreenCaptureKit (macOS 14.4+ / 15.1+) + Accelerate vDSP for DSP + Core Audio HAL channelMap for 5-channel routing + SwiftUI/AppKit hybrid for the touch operator UI + OSCKit for the visualizer bridge + Codable JSON for presets + a MOTU UltraLite mk5 driving five amps.** Capture is via ScreenCaptureKit (no BlackHole/Soundflower, no streaming-service SDKs); DSP is 4th-order Linkwitz-Riley biquad cascades via `vDSP_biquadm`; routing is `engine.outputNode.auAudioUnit.channelMap`. The architecture is the canonical pro-audio three-realm pattern with two — and only two — bridges between the audio render thread and everything else: a lock-free `MeterStore` (atomic flat struct, audio→world) and a lock-free `CommandQueue` (SPSC ring of POD enums, world→audio). No SwiftData, no AudioKit, no JUCE, no real-time stem separation in v1.

The dominant risks are (1) the audio render thread being a "different language" — any Swift runtime/alloc/lock/log inside a render block produces field-day glitches; (2) a hostile macOS environment that wants to auto-update, sleep the display, fail-over to built-in speakers when the MOTU bumps, and surface notifications mid-session; and (3) a vibroacoustic safety surface that demands per-channel peak + RMS limiters tied to a conservative *Sensitive* profile ceiling, with a session-dose governor and a contraindications card before any audio plays. The architecture and pitfalls research already propose a clean Phase 0–8 structure; this summary surfaces it for the roadmapper without modification.

## Key Findings

### Recommended Stack

The full prescription lives in STACK.md. The locked decisions:

**Core technologies:**
- **Swift + macOS 14.4+ (deploy on 15.1+)** — native, only platform with first-party system-audio capture + mature multi-channel Core Audio. No Intel, no iPadOS.
- **ScreenCaptureKit (`SCStream` + `capturesAudio = true`)** — the ONLY first-party path to capturing arbitrary system audio. Replaces BlackHole entirely. *Locked decision; do not re-litigate.*
- **AVAudioEngine + AVAudioSourceNode/SinkNode** — high-level node graph with the escape hatches we need for custom DSP nodes on the render thread.
- **Accelerate / vDSP (`vDSP_biquadm`, FFT)** — all DSP math; SIMD-accelerated on Apple silicon. No AudioKit, no Soundpipe.
- **Core Audio HAL `auAudioUnit.channelMap`** — unavoidable for >2 output channels. *This is the non-AVAudioEngine hop the architecture must own.*
- **SwiftUI primary + AppKit (`NSWindow`, `NSApp.presentationOptions`) for kiosk window behavior** — touch monitor UI; AppKit for the kiosk lockdown nobody else can do.
- **OSCKit (orchetect)** — visual companion bridge over UDP to localhost.
- **Codable + JSON files in `~/Library/Application Support/SoundTemple/Presets/`** — NOT SwiftData in v1 (greppable, hand-editable, atomic writes, no migration burden).
- **MOTU UltraLite mk5** — primary recommendation (18-in/22-out, USB-C class-compliant fallback, mature macOS driver). RME Babyface Pro FS as backup. *Avoid Focusrite Scarlett as primary; avoid Thunderbolt-only interfaces.*
- **Apple Developer ID + notarytool + LaunchAgent KeepAlive + auto-login** — distribution and kiosk pipeline. NOT App Store (sandbox breaks ScreenCaptureKit + LaunchAgent).

**Explicitly NOT used (anti-stack):** AudioKit, JUCE in v1, BlackHole/Soundflower, SwiftData v1, SwiftOSC, CoreData, App Store distribution, iPad as primary brain, Web Audio in production, real-time stem separation models, App Sandbox.

### Expected Features

The full taxonomy lives in FEATURES.md. The MVP gates v1 launch night.

**Must have for opening night (table stakes — T1–T18):**
- T1 System audio capture (Spotify / file / browser / Apple Music — *the Core Value*)
- T2 5-channel mono output to the MOTU
- T3 Frequency-band routing (sub→feet, low→root, low-mid→belly, mid-high→heart, high→head)
- T4/T5/T6 Master fader, per-zone faders, per-zone mute
- T7 Per-zone level meters + T15 session timer
- T8 Play/pause/stop transport
- T9 Audience profile picker (Sensitive / Standard / Intense — gain ceilings, NOT master scale)
- T10 Save/recall named presets
- T11 Channel calibration mode + T12 per-channel install-time gain trim
- **T13 + S1 + S2 Per-channel peak + RMS limiter, profile-tied — non-negotiable safety**
- T14 + R1–R10 Boot-to-app kiosk + reliability (no menu bar, no Dock, no notifications, no auto-update, KeepAlive, watchdog)
- T16/S4 Single-touch panic stop (1.5s fade-to-silence)
- T17 Recoverable from power cycle, T18 No-internet operation
- D2 One-screen operator UI, D3 spectral-distribution display, D4 body-zone labels everywhere
- D11 Visible ceiling line on meters, D12 fade-in/out on session start/end
- D15 Service mode behind PIN gesture, D16 logs to disk
- S5 Pre-session contraindications card (operator-confirmed before audio plays)

**Should have / differentiators (D-series — first month after launch):**
- D1 Visual companion display (separate process over OSC) — *biggest experiential lift; defer until audio is rock-solid; stub OSC emission early*
- D5 Pre-show audition mode, D7 Now-playing metadata, D8 Silence detection
- D9 Time-based session arc presets (Settle/Build/Peak/Release/Integration)
- D13 Persistent session-active status, D14 Install-team channel-test sequence
- S7 Service-gated max-loudness governor

**Defer to v2+ (explicit anti-features for v1):**
- Real-time stem separation (htdemucs needs 2–6s lookahead; v2 = opportunistic background pre-process + crossfade)
- iPad-as-remote (no operator demand yet; current stack is touch monitor)
- Streaming SDK integrations (Spotify/Apple Music) — system-audio capture is the contract
- Multi-venue / cloud sync, accounts, social features, voice control, AI-curated sessions
- Per-zone EQ knobs (the band split IS the EQ — operators are not engineers)
- In-app library/playlist (the source app is the library)
- Effects rack, beat detection, generic scene/cue automation
- Real-time analytics dashboard, multi-display engineer view, login accounts

### Architecture Approach

Three realms, two bridges. Full detail in ARCHITECTURE.md.

```
UI REALM (main thread)  ◄──┐                       ┌──► WORKER REALM (background)
  SwiftUI views          │                       │     CaptureSource (SCStream)
  SessionRunner          │  CommandQueue         │     OSCEmitter
  AppState (@Observable) │  (UI → audio,         │     PresetStore
                         │   SPSC ring of POD)   │     Logger, HALWatcher
                         │                       │
                         │  MeterStore           │
                         │  (audio → world,      │
                         │   atomic flat struct) │
                         ▼                       ▲
              AUDIO REALM (real-time render thread — NO RUNTIME, NO ALLOC, NO LOCKS)
                  AVAudioEngine → SourceNode → BandSplit (vDSP_biquadm LR4)
                  → 5× ZoneChannel (limiter+gain+mute) → Mixer + channelMap → HAL
```

**Major components:**
1. **AudioEngine + AudioGraph** — single owner of `AVAudioEngine`; constructs the node topology; the only module that touches the engine directly.
2. **CaptureSource (protocol)** — `ScreenCaptureSource`, `FileCaptureSource`, `TestToneSource`. All write into the `CaptureRingBuffer` on their delegate queue.
3. **CaptureRingBuffer / CommandQueue / MeterStore** — the three lock-free primitives in `Audio/RealTime/`. *Folder convention is enforcement; PRs into that folder require manual audit.*
4. **SessionRunner + SessionState** — owns session lifecycle, profile, arc envelope, timer; pushes Commands to the audio realm; reads MeterStore via MeterPublisher.
5. **OperatorView + ServiceMode + CalibrationFlow** — SwiftUI touch UI; ServiceMode is PIN-gated and hosts ChannelTrimEditor / InterfacePicker / LogViewer.
6. **OSCEmitter** — 60 Hz snapshot of MeterStore → OSC bundle → UDP localhost:9000. Visualizer is a SEPARATE PROCESS.
7. **HALWatcher + KioskHost + Logger + PresetStore** — supporting workers (device-change recovery, NSWindow kiosk options, swift-log file backend, atomic JSON preset persistence).

**The cardinal architectural rule:** Only two things cross the audio realm boundary — `MeterStore` (atomic outbound) and `CommandQueue` (SPSC inbound). Every glitch you'll ever debug starts with someone violating this.

### Critical Pitfalls

Top 5 of 25 cataloged in PITFALLS.md. Each has a phase owner.

1. **Render block performs Swift runtime call → glitches under load (Pitfall 5)** — *owned by Phase 3.* Mark every render closure `// MARK: REAL-TIME — NO ALLOC, NO LOCKS, NO SWIFT RUNTIME`. Pre-allocate everything at engine startup. Periodic Instruments → Audio template audit; PRs into `Audio/RealTime/` get manual review.
2. **Channel map drifts after USB unplug/replug; audio fails over to built-in speakers (Pitfalls 3 & 4)** — *owned by Phase 1.* Pin MOTU by UID, not name. Subscribe to `AVAudioEngineConfigurationChangeNotification`; on every config change, re-validate device + re-set channelMap + log it. NEVER auto-fail-over — if the MOTU is gone, the bed is silent and the operator UI says so.
3. **ScreenCaptureKit silently captures DRM-protected silence (Apple Music HLS); operator thinks app is broken (Pitfall 1)** — *owned by Phase 2.* Detect "stream is silence for >N seconds while Now Playing reports active" → operator banner. Document Apple Music as may-not-work; default the venue to Spotify and local files.
4. **Vibroacoustic exposure exceeds therapeutic window → guest feels nauseous (Pitfall 9, paired with transducer over-drive Pitfall 8)** — *owned by Phase 5.* Conservative Sensitive ceiling; per-channel HPF (20 Hz) + LPF + true-peak limiter (-3 dBFS) + RMS limiter sized to the transducer's continuous power; session-dose governor (auto-fade master if >85% RMS for >5 min in Sensitive). Contraindications card (S5) gates session start.
5. **macOS auto-updates / sleeps / surfaces notifications mid-session, breaking the kiosk (Pitfalls 11, 13, 18, 19)** — *owned by Phase 0.* Pin macOS 15.1+; disable auto-update; disable system sleep (`pmset -a sleep 0`); disable display sleep via `IOPMAssertion`; kiosk user is non-admin with no Apple ID / iCloud / Calendar / Mail / Bluetooth; permanent Do Not Disturb; full-screen `NSWindow` with `.hideMenuBar | .hideDock | .disableProcessSwitching | .disableForceQuit`; LaunchAgent KeepAlive for crash recovery.

(Other notable pitfalls: sample-rate mismatch causing pitch shift (#6, Phase 2), feet/root phase cancellation in low end (#7, Phase 5), Mac mini overheating in concealed rack (#12, Phase 8 + venue-build coordination), ground loop hum at 60 Hz (#14, Phase 8 + install runbook), wrong preset loaded with no confirm step (#16, Phase 6), building UI before audio works — sunk-cost trap (#20, Phase 0 discipline), premature stem-separation rabbit hole (#21, Phase 0 discipline), first-show jitters from no real-venue rehearsal (#25, Phase 8).)

## Implications for Roadmap

The architecture and pitfalls research already propose a Phase 0–8 structure with clean dependency arrows. The roadmapper should adopt this structure with minimal modification. Critical-path is **Phase 0 → 1 → 2 → 3 → 4 → 5 → 8**, with Phases 6 and 7 branchable off Phase 4. Estimated 4–5 months solo, ~3 months with a second engineer on UI/visualizer.

### Phase 0: Project Skeleton + Kiosk Shell
**Rationale:** The kiosk environment must be locked down BEFORE any UI craft, or every later phase fights notification banners, auto-updates, and display sleep. Also gates the discipline (Pitfalls 20, 21).
**Delivers:** Empty Xcode project, folder structure (`Audio/RealTime/` enforcement folder), kiosk `NSWindow` with presentationOptions, LaunchAgent + auto-login on a test Mac mini, swift-log to disk, Screen Recording permission self-check (`CGPreflightScreenCaptureAccess`), system sleep disabled, display sleep disabled via `IOPMAssertion`, auto-update disabled, kiosk user stripped of Apple ID / iCloud / Calendar / Bluetooth, single notarized build to prove the pipeline.
**Avoids:** Pitfalls 2, 11, 13, 18, 19, 20, 21, 22.
**Hardware critical-path gate:** Touch monitor + Mac mini must be on hand by mid-Phase 0 for early gesture validation.

### Phase 1: Audio Output Path (test-tone to interface)
**Rationale:** Channel mapping is the riskiest hardware contract. Validate it with a generated sine wave before introducing capture or DSP complexity. Channel-map persistence under USB events is part of "Phase 1 done," not a Phase 8 polish item.
**Delivers:** AudioEngine + AudioGraph with one `AVAudioSourceNode` emitting 5 distinct test signals, ChannelMapper sets `auAudioUnit.channelMap = [0,1,2,3,4]` to MOTU outs 1–5, MOTU pinned by UID, CalibrationHarness UI ("click each ring, hear the corresponding zone"), HALWatcher subscribes to config-change notifications and re-applies channelMap.
**Uses:** AVAudioEngine, Core Audio HAL, AppKit kiosk shell from Phase 0.
**Avoids:** Pitfalls 3, 4 (the channel-drift family).
**Hardware critical-path gate:** MOTU UltraLite mk5 + amps + at least one transducer on hand.

### Phase 2: Capture Source (file first, then ScreenCaptureKit)
**Rationale:** File capture lets us develop the ring buffer + source node + offline-render tests without the SCStream TCC prompt complicating CI. ScreenCaptureKit comes second because its edge cases (DRM silence, sample-rate mismatch) are real and need surface area to debug.
**Delivers:** `CaptureSource` protocol; `FileCaptureSource` (AVAudioFile → ring buffer); `CaptureRingBuffer` (lock-free SPSC, 250–500 ms capacity); `ScreenCaptureSource` (SCStream + audio output → CMSampleBuffer → AVAudioPCMBuffer → ring); `AVAudioConverter` between capture and engine for sample-rate safety; DRM-silence detection banner.
**Uses:** ScreenCaptureKit, AVAudioConverter, the ring-buffer primitive in `Audio/RealTime/`.
**Avoids:** Pitfalls 1 (DRM silence), 6 (pitch shift from sample-rate mismatch).

### Phase 3: Band Split + Per-Zone Channels
**Rationale:** This is the magic. Once Phase 2 delivers a captured stream playing on output 1, Phase 3 turns it into haptic art. This is the FIRST phase where render-thread discipline becomes load-bearing.
**Delivers:** `BandSplitProcessor` — 4th-order Linkwitz-Riley crossovers via `vDSP_biquadm` at 90 / 220 / 700 / 2500 Hz (from the prototype); `ZoneChannel` (per-zone gain + mute, no limiter yet); offline-render test asserting expected spectral magnitudes per zone. Render-block discipline enforced from day one. Deliberate "torture test" (UI tap-storm during playback, listen for clicks).
**Uses:** Accelerate vDSP, AVAudioSourceNode in `Audio/RealTime/`.
**Avoids:** Pitfall 5 (real-time render block discipline), Pitfall 21 (stem-separation rabbit hole).

### Phase 4: MeterStore + UI Meters + Operator UI
**Rationale:** First phase where SwiftUI gets serious craft. The audio engine API surface is contractually defined by Phase 3's end; UI builds against that contract. Operator's "what is the song doing right now?" diagnostic surface is core, not polish.
**Delivers:** `MeterStore` (atomic flat struct, per-zone RMS/peak from sink-node taps); `MeterPublisher` (CADisplayLink @60 Hz → `@Observable` view-model); `OperatorView` (octagon stage, channel strips with live meters, master fader, zone faders, mutes, body-zone labels); spectral-distribution display (D3 — pre-band-split RMS adjacent to per-zone meter); `SessionState` + `SessionRunner`; `CommandQueue` end-to-end; one-tap calibration entry from operator screen.
**Uses:** SwiftUI + AppKit for sliders if SwiftUI feels laggy on touch monitor.
**Avoids:** Pitfalls 10 (operator can't diagnose "off" song), 17 (calibration drift), 22 (touch UX).

### Phase 5: Profiles + Limiters + Safety
**Rationale:** Vibroacoustic safety is load-bearing — the bed cannot ship to paying guests without per-channel peak + RMS limiters tied to a conservative Sensitive ceiling. Profile picker, limiter, ceiling visualization, and panic-stop are co-designed and ship together.
**Delivers:** `Profile` model (Sensitive/Standard/Intense per-zone gain ceilings); per-zone HPF (20 Hz, transducer protection) + LPF + true-peak limiter at -3 dBFS + RMS limiter sized to transducer continuous power rating; profile picker UI in setup flow; visible ceiling line on meters (D11) corresponding to active limiter; panic-stop fade-to-silence (T16/S4); contraindications card (S5) gating session start; per-channel polarity flip in calibration; low-end interaction check (feet+root sweep with accelerometer/mic on bed).
**Uses:** vDSP envelope follower + soft-knee compressor → brick wall.
**Avoids:** Pitfalls 7 (phase cancellation), 8 (over-drive damage), 9 (vibroacoustic exposure), 15 (HVAC over-push).
**Note:** This phase MUST include the session-dose governor (auto-fade if >85% RMS for >5 min in Sensitive), not just instantaneous limiting.

### Phase 6: Presets + Service Mode
**Rationale:** Without preset save/recall, every session is a manual redial; without service mode, the operator either can't reach calibration or can break the install. These ship together because service-mode hosts the install-time-only fields.
**Delivers:** `Preset` (Codable) + `PresetStore` (atomic JSON in `~/Library/Application Support/SoundTemple/Presets/`); save/load/delete UI with full-screen confirm-on-load sheet ("About to load: X. Profile: SENSITIVE. Master ceiling: 75%."); persistent active-preset header during sessions; profile color coding throughout UI; ServiceMode behind PIN gesture (long-press brand for 5s → PIN); ChannelTrimEditor; InterfacePicker; LogViewer; "last calibrated" age prompt at >90 days.
**Avoids:** Pitfalls 16 (wrong preset loaded), 17 (calibration drift).

### Phase 7: OSC Emission + Visual Companion (parallelizable from Phase 4)
**Rationale:** OSC schema can be defined as soon as MeterStore exists (Phase 4 end). The visualizer itself is a SEPARATE PROCESS — separate Xcode project or Three.js page — and can be built in parallel by a second engineer. Process boundary is architectural, not optional.
**Delivers:** `OSCEmitter` (60 Hz timer, snapshot MeterStore, `OSCBundle` to `udp://localhost:9000`); OSC schema (`/zone/N/rms`, `/zone/N/peak`, `/fft/mag` blob, `/master/gain`, `/profile`); visualizer (separate process — Three.js webview or SwiftUI MetalKit app) renders the octagonal body-down luminance gradient with each ring pulsing on its zone's RMS; "no OSC for >2s → calm baseline" graceful degradation.
**Uses:** OSCKit, UDP localhost only (never 0.0.0.0).
**Avoids:** Pitfall 23 (visualizer crash takes down audio).

### Phase 8: Hardening
**Rationale:** Permanent venue install must survive USB bumps, sleep/wake, kernel panics, OS quirks, ground loops, HVAC, heat, and a Friday night with eight guests on the bed. This is the gate to opening night.
**Delivers:** HALWatcher device-recovery loop verified by deliberate cable yanks; audio-engine watchdog (restart on render-thread fault); LaunchAgent KeepAlive verified by `kill -9` 10× and `sudo reboot` 5×; rolling log retention with disk-space monitoring; fade-in/out on session start/end; Instruments → Audio + Time Profiler audit (zero `swift_retain`/`malloc`/`objc_msgSend` on render thread); hum check at venue with all amps powered; 4-hour stress test in install rack with chip-temp logging; sample-rate correctness (440 Hz reference plays at 440 Hz at the transducer); soft-launch session with friends-of-team at least one week before public open; installer on-site for first three real sessions.
**Avoids:** Pitfalls 12 (overheat), 14 (ground loop), 24 (logs fill disk), 25 (first-show jitters); also re-verifies 3, 4, 5, 11, 18, 19.

### Phase Ordering Rationale

- **Phase 0 before 1 because** kiosk lockdown must be in place before *any* UI work; the kiosk discipline gates Pitfalls 20/21 (UI-before-audio sunk cost, stem-separation rabbit hole).
- **Phase 1 before 2 because** channel mapping is the riskiest hardware contract; validate it with a synthesized sine wave before adding capture's complexity (DRM, sample-rate, TCC).
- **Phase 2 before 3 because** band split needs a captured stream to split; offline-render tests can develop with file capture before SCStream comes online.
- **Phase 3 before 4 because** the audio-engine API surface is the contract the UI binds to; UI built earlier (Pitfall 20) becomes load-bearing prototype that resists refactor.
- **Phase 4 before 5 because** the limiter ceiling line (D11) is drawn ON the meter; meters must exist before profile-tied limiters can be visualized.
- **Phase 5 before 6 because** preset state must include the profile and the limiter ceiling, both defined in Phase 5.
- **Phase 6 and 7 parallelizable** off Phase 4 — service mode and OSC emission are independent of the safety brick.
- **Phase 8 last** because hardening verifies everything else end-to-end under venue conditions.

### Hardware Procurement Critical Path

**Order immediately, before Phase 0 starts:**
- Mac mini M-series (deployment unit — *not* a developer's MacBook; subtle differences in thermal envelope and USB chipset matter)
- MOTU UltraLite mk5 (USB-C; pin by UID at first opportunity)
- 27"+ touch monitor (validate gestures in Phase 0; do NOT discover touch-target issues at Phase 4)
- One transducer + amp (enough to validate one channel in Phase 1; full set of 5 by Phase 5)
- Apple Developer Program membership ($99/yr) — Developer ID Application certificate is required for the notarized build that ships at the end of Phase 0.

These are blockers — no software phase can complete its acceptance criteria without the corresponding hardware in hand.

### Research Flags

**Phases likely needing deeper research during planning (`/gsd-research-phase`):**
- **Phase 5 (Limiter + safety):** RMS limiter design tied to a *specific transducer's* continuous-power spec needs a small DSP design pass once the actual Dayton/Earthquake/Clark unit is chosen. Vibroacoustic session-dose governor curve has thin literature for shared-bed group use. *Flag for research at Phase 5 start.*
- **Phase 7 (OSC + visualizer):** Visualizer rendering technology choice (Three.js vs. SwiftUI MetalKit vs. tiny separate Swift app) deserves a small spike — the OSC schema is locked but the receiver is not. Aesthetic discovery needed against the prototype's existing analyser behavior.
- **Phase 8 (Hardening):** Install-runbook artifacts (rack ventilation spec, single-circuit AC, ground-lift DI requirements, Apple Configurator vs. LaunchAgent decision tree) are venue-specific and benefit from an installer-perspective research pass before the install week.

**Phases with well-documented patterns (skip research-phase, proceed direct to plan):**
- **Phase 0 (Kiosk shell):** LaunchAgent + NSWindow presentationOptions + IOPMAssertion + auto-login is a standard recipe; STACK.md and PITFALLS.md cover it.
- **Phase 1 (Audio output):** AVAudioEngine + `auAudioUnit.channelMap` is documented in ARCHITECTURE.md; pattern is direct.
- **Phase 2 (Capture):** ScreenCaptureKit + ring buffer + AVAudioConverter — patterns covered; edge cases enumerated in PITFALLS.md.
- **Phase 3 (Band split):** Linkwitz-Riley 4-pole biquads via `vDSP_biquadm` — Apple-documented, tested pattern.
- **Phase 4 (Meters + UI):** MeterStore atomic + CADisplayLink + `@Observable` — fully specified in ARCHITECTURE.md.
- **Phase 6 (Presets):** Codable JSON + ServiceMode PIN gate — direct.

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | Apple frameworks verified against current docs; MOTU verified against vendor specs; OSCKit verified active. macOS version floor is HIGH (14.4+); specific 15.x patch number is MEDIUM — verify against current Apple release notes when provisioning the install machine. |
| Features | HIGH | Cross-confirmed across vibroacoustic therapy, sound-bath facilitation, DJ-controller, wellness wearable, spa multi-zone audio, and AV control kiosk lineages. MEDIUM only on specific safety thresholds (vibroacoustic literature is consistent on contraindications, less consistent on amplitude limits for shared-bed group use). |
| Architecture | HIGH | Three-realm + two-bridge structure is the canonical pro-audio Swift pattern; verified against Apple WWDC guidance, Tasty Pixel canon, and SignalKit exemplar. MEDIUM only on the specific build-order proposal (depends on team velocity and parallelizability). |
| Pitfalls | HIGH | AVAudioEngine/ScreenCaptureKit failure modes well-documented in Apple forums and pro-audio Swift community. HIGH for vibroacoustic safety. MEDIUM for venue-installation electrical pitfalls (depends on the specific room build at The School). |

**Overall confidence:** HIGH

### Gaps to Address

- **Specific transducer model not yet chosen** (Dayton BST-1 vs. Earthquake Q10B vs. Clark Synthesis class). Limiter ceilings (Phase 5) and HPF cutoff are sized to the chosen unit's continuous-power spec; defer Phase 5 final tuning until the unit is selected and bench-tested.
- **Venue electrical environment (single AC circuit availability, ground reference, HVAC noise floor at the bed location)** is unknown until the venue build progresses. Pitfalls 14 (ground loop) and 15 (HVAC masking) cannot be fully prevented in software; document install-runbook requirements early so the venue build accommodates them.
- **macOS revision pinning** — recommend 15.1+, but the specific patch number to freeze should be re-verified against Apple release notes the week of provisioning. Build CI to re-test against any candidate macOS update *before* deploying to the install Mac.
- **MediaRemote framework (D7 now-playing)** — private API; treat as best-effort, optional. Wrap in a feature flag so it can be disabled if a future macOS locks it down.
- **Visualizer technology choice** (Three.js / SwiftUI Metal / Unreal) is not locked. Phase 7 research-phase should make this call.
- **Touch monitor wake-on-touch behavior** varies by monitor model — needs hands-on validation in Phase 0 with the actual unit, not a substitute.

## Sources

Aggregated from STACK.md, FEATURES.md, ARCHITECTURE.md, PITFALLS.md.

### Primary (HIGH confidence)
- Apple — ScreenCaptureKit documentation
- Apple — AVAudioEngine / AVAudioSourceNode / AVAudioSinkNode
- Apple — vDSP / Accelerate (biquadm, FFT)
- Apple — Synchronization (Atomic) Swift 5.10
- Apple — `@Observable` macro / Observation framework
- Apple — CADisplayLink
- Apple — Signing Mac Software with Developer ID
- Apple — Set Single App Mode in Apple Configurator
- Apple — Privacy access for Screen Recording (TCC)
- Apple — Avoid Heap Allocations on the Audio Thread (WWDC 2017)
- Tasty Pixel — Four common mistakes in audio development (Michael Tyson)
- Tasty Pixel — TPCircularBuffer
- GitHub — orchetect/OSCKit
- GitHub — CastorLogic/SignalKit
- Sweetwater — MOTU UltraLite mk5
- OSHA Occupational Noise Exposure overview
- Dieter Rams — Ten Principles of Good Design

### Secondary (MEDIUM confidence)
- Apple Developer Forums — AVAudioEngine and Multiroute / channel mapping
- orjpap blog — AVAudioSourceNode/SinkNode guide
- GitHub Issue — ScreenCaptureKit -3805 on macOS 15
- Eclectic Light — AppKit and SwiftUI explainer
- Yamaha ProVisionaire Touch Kiosk
- Vibroacoustic therapy contraindications (The Great Awakening, MelioGuide)
- Whole-body vibration — Wikipedia + PMC
- Alin Panaitiu — Restarting macOS apps automatically on crash
- Swift Forums — Real-time audio DSP in pure Swift

### Tertiary (LOW confidence — flag for validation during phase)
- Specific macOS 15.x patch number for SCStream stability
- MediaRemote framework (D7) — private API
- Specific transducer continuous-power ratings — depend on chosen unit

---
*Research completed: 2026-04-25*
*Ready for roadmap: yes*
