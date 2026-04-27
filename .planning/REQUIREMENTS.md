# Requirements: SoundTemple

**Defined:** 2026-04-27 (re-scoped from 51 reqs / 9 phases → 15 reqs / 3 phases)
**Core Value:** A person sitting at a Mac can play any audio and have it instantly distributed across the 5 zones of the bed in a way that feels right in the body.

## v1 Requirements (software-only spatial audio controller)

### Audio Engine

- [ ] **ENG-01**: User can pick a local audio file as the source via standard macOS file picker (mp3 / m4a / wav / flac)
- [ ] **ENG-02**: User can pick "system audio" as the source via ScreenCaptureKit (captures Spotify / YouTube / Apple Music / browser tab / any process audio)
- [ ] **ENG-03**: User can pick the output device — any Core Audio device with ≥5 channels (interface picker driven by AVAudioSession devices)
- [ ] **ENG-04**: User can map output channel indices to the 5 zones (defaults: Head=1, Heart=2, Belly=3, Root=4, Feet=5; editable in operator UI)
- [ ] **ENG-05**: App splits the source into 5 frequency bands via 4th-order Linkwitz-Riley crossovers at 90 / 220 / 700 / 2500 Hz
- [ ] **ENG-06**: Real-time render produces no audible glitching under sustained UI interaction (zero allocations on the audio render thread)

### Operator UI

- [ ] **UI-01**: Octagon visualizer pulses to per-zone spectral energy in real time (port of HTML prototype design language to SwiftUI)
- [ ] **UI-02**: Each zone displays a per-zone level meter (RMS + peak), per-zone fader, mute toggle, and body-zone label (Head/Heart/Belly/Root/Feet)
- [ ] **UI-03**: Master fader with output level meter
- [ ] **UI-04**: Transport controls — play, pause, stop — with a visible session timer
- [ ] **UI-05**: Single-button panic stop fades the master to silence over 1.5 seconds, reachable from any view

### Scenes & Calibration

- [ ] **SCN-01**: User can save the current state as a named scene (zone gains + zone trims + polarity flips + crossover frequencies + source target + channel map)
- [ ] **SCN-02**: User can recall a scene; recall shows a confirm dialog with the target settings before applying
- [ ] **SCN-03**: Per-zone install-time gain trim (dB offset) and per-zone polarity flip — for fixing wiring without re-cabling
- [ ] **SCN-04**: User can edit the crossover frequencies in the active scene; band split updates within one render quantum (~5 ms at 48kHz/256-sample buffer)

## v2 Requirements (Future Milestone — Venue Install)

Deferred until SoundTemple ships as a venue-installed product with operator staff at The School. These are *not* in the current roadmap; they live here so we don't lose them.

- Kiosk shell, LaunchAgent, Developer ID notarization, boot-to-app
- Audience profiles (Sensitive / Standard / Intense) with per-profile gain ceilings
- Contraindications card gating session start
- Per-zone true-peak limiter (-3 dBFS) + RMS limiter sized to transducer continuous-power spec
- Session-dose governor (auto-fade if any zone runs hot too long)
- Service mode behind PIN gesture (operator-staff-only access to install editors)
- iPad operator remote over OSC
- OSC + 3D visual companion on a separate display
- Sleep/wake recovery, USB-yank channel-map self-healing, hardening

## v3 Requirements (Future)

- AI stem separation — operator drags vocals → head, bass → feet, etc. (htdemucs-class model with rolling lookahead + crossfade)
- Time-based scene automation — sweep audio from feet to head over N seconds
- Multi-bed support (Sonos-style room linking)

## Out of Scope (with reasons)

| Feature | Reason |
|---|---|
| Per-zone EQ knobs | The band split IS the EQ; explicit EQ pushes operators toward engineer-mode and breaks "as little design as possible" (Rams) |
| Effects rack (reverb, delay, distortion) | Source music has its own production; we are a router, not a producer |
| Beat detection / auto-mixing | The operator IS the curator; auto-mixing produces uncanny results |
| In-app music library / playlist | The source app (Spotify, etc.) IS the library; we are a router, not a media player |
| Browser as production engine | `getDisplayMedia` audio is fragile; native macOS only |
| iPad as the primary brain (no Mac) | iOS sandbox blocks Spotify/Apple Music capture |
| Streaming SDK integrations (Spotify, Apple Music API) | System-audio capture is universal and avoids per-service contract risk |
| Voice control / AI session curation | Speculative; no demonstrated demand |
| Real-time analytics / engineer view | Not a hands-on-the-mixer product |
| Login accounts / per-user permissions | Single-user, single-machine controller |

## Traceability

Filled in at roadmap creation.

| Requirement | Phase | Status |
|---|---|---|
| ENG-01 .. ENG-06 | Phase 1: Audio Engine | Pending |
| UI-01 .. UI-05 | Phase 2: Operator UI | Pending |
| SCN-01 .. SCN-04 | Phase 3: Scenes & Calibration | Pending |

**Coverage:** 15 v1 requirements, all mapped to one of 3 phases. Zero unmapped.

---
*Requirements re-scoped: 2026-04-27 — venue-kiosk concerns moved to v2/v3 milestones; v1 is a working software audio controller you can run on your laptop.*
