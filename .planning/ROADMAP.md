# Roadmap: SoundTemple

## Overview

SoundTemple v1 is a macOS spatial audio controller for the custom 5-zone octagonal sound bed at The School (Greenpoint, Brooklyn). v1 is a normal macOS app — open it on a Mac, pick a source, hit play, the bed comes alive. No kiosk, no operator-staff workflow, no AI stems — those are v2/v3 milestones once the audio engine is rock solid.

Three phases: build the audio backbone, build the operator UI on top of it, then add scenes + calibration so the user can save room states and fix wiring without re-cabling.

## Phases

**Critical path:** 1 → 2 → 3 (linear).

- [ ] **Phase 1: Audio Engine** — Pick a source (file or system audio), pick an output device, send 5-band split audio to 5 mono channels of any multi-out interface
- [ ] **Phase 2: Operator UI** — SwiftUI app with octagon visualizer, channel strips, master, transport, panic stop — driven by the Phase 1 engine
- [ ] **Phase 3: Scenes & Calibration** — Save/recall named scenes, per-zone trim + polarity flip for fixing wiring without re-cabling

## Phase Details

### Phase 1: Audio Engine
**Goal**: A normal macOS app — placeholder UI is fine — plays a local audio file or captures system audio, splits it into 5 frequency bands via 4th-order Linkwitz-Riley crossovers, and outputs 5 mono channels to a user-selected Core Audio device with no audible glitches.
**Depends on**: Nothing (first phase)
**Requirements**: ENG-01, ENG-02, ENG-03, ENG-04, ENG-05, ENG-06
**Success Criteria** (what must be TRUE):
  1. User opens the app, picks a local MP3 / WAV file, picks an audio interface with ≥5 outs, and hears the song split across the 5 outputs with sub-bass on output 5 (Feet) and highs on output 1 (Head).
  2. User picks "System Audio" as the source, starts a Spotify (or YouTube, or browser) track, and hears it routed through the 5-channel output via ScreenCaptureKit.
  3. With the engine running for 10 minutes against a UI tap-storm, no audible clicks or dropouts; Audio Instruments trace shows zero `swift_retain`/`malloc`/`objc_msgSend` calls inside the render block.
  4. User unplugs and replugs the audio interface; the engine recovers within 5 seconds and resumes routing to the correct outputs.
**Plans**: TBD

### Phase 2: Operator UI
**Goal**: A SwiftUI app window — same grayscale Apple-style design language as the HTML prototype — shows the octagon visualizer pulsing to live audio, five channel strips with body-zone labels, a master fader with output meter, transport controls, and a panic stop. The source/output pickers from Phase 1 get cleaned up into the operator UI.
**Depends on**: Phase 1
**Requirements**: UI-01, UI-02, UI-03, UI-04, UI-05
**Success Criteria** (what must be TRUE):
  1. User opens the app and sees a single window: octagon stage on the left, five channel strips on the right (Head/Heart/Belly/Root/Feet), master controls in the top bar — no tabs, no scrolling, no hidden drawers.
  2. While audio plays, every per-zone meter updates at 60 Hz, the octagon rings pulse on per-zone RMS, and the master meter shows overall output level.
  3. User can move the master fader, any per-zone fader, and toggle mute on any zone — all reflected at the bed within one render quantum (~5 ms).
  4. User can hit the panic stop and the master fades to silence over 1.5 seconds without a hard cut.
  5. Visual fidelity matches the HTML prototype's grayscale-monochrome design language (Apple HIG + Dieter Rams).
**Plans**: TBD
**UI hint**: yes

### Phase 3: Scenes & Calibration
**Goal**: User can save the current state (source target, zone gains, zone trims, polarity flips, crossover frequencies) as a named scene, recall it later behind a confirm dialog, and use calibration fields to fix wiring mistakes (per-zone polarity flip + dB trim) without re-cabling the bed.
**Depends on**: Phase 2
**Requirements**: SCN-01, SCN-02, SCN-03, SCN-04
**Success Criteria** (what must be TRUE):
  1. User saves the current state as "Default", later recalls it, and sees a confirm dialog showing the target settings before applying.
  2. User flips polarity on the Belly zone; the wiring correction takes effect in real time without restarting the engine.
  3. User adjusts a per-zone dB trim and the trim persists across app restarts (atomic JSON in `~/Library/Application Support/SoundTemple/Scenes/`).
  4. User edits the crossover frequencies in the active scene and the band split updates within one render quantum.
**Plans**: TBD
**UI hint**: yes

## Progress

| Phase | Plans | Status | Completed |
|-------|-------|--------|-----------|
| 1. Audio Engine | 0/TBD | Not started | - |
| 2. Operator UI | 0/TBD | Not started | - |
| 3. Scenes & Calibration | 0/TBD | Not started | - |

---
*Roadmap re-scoped: 2026-04-27 (9 venue-install phases → 3 software-app phases). Old kiosk phase plans archived in `.planning/_archived/v0-venue-kiosk-scope/`.*
