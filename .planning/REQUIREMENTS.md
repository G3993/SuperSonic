# Requirements: SoundTemple

**Defined:** 2026-04-27
**Core Value:** A venue operator can pick *any song* and the room immediately feels right — the audio reaches the right body zones at the right intensity, every time, without manual mixing.

## v1 Requirements

Requirements for the v1 release that opens the permanent installation at The School. Every requirement maps to exactly one roadmap phase.

### Kiosk & Reliability

- [ ] **KSK-01**: App boots automatically when the Mac mini powers on (auto-login + LaunchAgent)
- [ ] **KSK-02**: App restarts automatically within 30 seconds if it crashes
- [ ] **KSK-03**: App takes over the entire screen with no menu bar, Dock, or window chrome
- [ ] **KSK-04**: System sleep, display sleep, and screen saver are disabled while the app runs
- [ ] **KSK-05**: macOS auto-update is disabled and notifications are suppressed (Do Not Disturb)
- [ ] **KSK-06**: App self-checks Screen Recording permission on startup and surfaces a remediation card if missing
- [ ] **KSK-07**: App writes rolling logs to disk with size cap and rotation
- [ ] **KSK-08**: App operates fully offline (no internet required during a session)

### Audio Output

- [ ] **OUT-01**: App detects and binds to a class-compliant USB audio interface (MOTU UltraLite mk5 primary, RME Babyface Pro FS backup) by stable device UID
- [ ] **OUT-02**: App emits 5 distinct mono channels mapped to physical outputs 1–5 of the bound interface (Head=1, Heart=2, Belly=3, Root=4, Feet=5)
- [ ] **OUT-03**: App re-validates and re-applies the channel map on every Core Audio configuration-change notification (USB unplug/replug, sample-rate change)
- [ ] **OUT-04**: App refuses to fail-over to the built-in Mac speaker; if the bound interface is missing, the bed is silent and the operator UI shows it

### Audio Capture

- [ ] **CAP-01**: App captures arbitrary system audio using ScreenCaptureKit (macOS 14.4+)
- [ ] **CAP-02**: App can play a local audio file as an alternative source (file picker in operator UI)
- [ ] **CAP-03**: App handles sample-rate mismatch between captured stream and engine via AVAudioConverter without pitch shift
- [ ] **CAP-04**: App detects DRM-induced silence (e.g., Apple Music HLS) and surfaces an operator-visible banner within 2 seconds
- [ ] **CAP-05**: App recovers cleanly from sleep/wake — captured stream resumes without restart

### Band Routing & DSP

- [ ] **DSP-01**: App splits the captured stream into 5 zones via 4th-order Linkwitz-Riley crossovers at 90 / 220 / 700 / 2500 Hz (configurable in service mode)
- [ ] **DSP-02**: App applies a 20 Hz high-pass filter per zone for transducer protection
- [ ] **DSP-03**: App routes Sub→Feet, Low→Root, Low-Mid→Belly, Mid-High→Heart, High→Head with no audible glitching under sustained load (zero render-thread allocations)
- [ ] **DSP-04**: Per-zone polarity flip is available in service-mode calibration to address phase cancellation between adjacent zones

### Operator UI — Live Controls

- [ ] **UI-01**: Operator UI displays a single screen: octagon stage on the left, 5 channel strips on the right, master controls in a top bar
- [ ] **UI-02**: Per-zone level meters (RMS + peak) update at 60 Hz with the body-zone label visible (Head/Heart/Belly/Root/Feet)
- [ ] **UI-03**: Master fader controls overall output level
- [ ] **UI-04**: Each zone has its own fader for level, and a Mute toggle
- [ ] **UI-05**: A spectral-distribution display shows the captured signal's energy across the 5 zone bands pre-routing
- [ ] **UI-06**: Each meter shows a visible ceiling line corresponding to the active limiter ceiling for the selected profile
- [ ] **UI-07**: A single-touch panic stop fades the master to silence over 1.5 seconds and is reachable from any screen

### Sessions & Profiles

- [ ] **SES-01**: Operator can pick an audience profile (Sensitive / Standard / Intense) before starting a session; profile sets per-zone gain ceilings, NOT a master scaler
- [ ] **SES-02**: Operator can start, pause, resume, and stop a session with explicit transport controls
- [ ] **SES-03**: Session start fades audio in over 2 seconds; session end fades out over 3 seconds (no jarring cuts)
- [ ] **SES-04**: A session timer displays elapsed time visibly during playback
- [ ] **SES-05**: A pre-session contraindications card lists conditions (pacemaker, pregnancy first trimester, epilepsy, recent cardiac event, DVT, gallstones) and requires operator confirmation before audio plays

### Safety & Limiters

- [ ] **SAF-01**: Per-zone true-peak limiter clamps output at -3 dBFS to protect transducers and ears
- [ ] **SAF-02**: Per-zone RMS limiter is sized to the chosen transducer's continuous-power rating (parameter set per install)
- [ ] **SAF-03**: Session-dose governor auto-fades master if any zone exceeds 85% of its RMS ceiling for >5 minutes in the Sensitive profile
- [ ] **SAF-04**: Service-mode max-loudness governor caps the master at an install-tunable absolute ceiling (cannot be exceeded from operator UI)

### Presets

- [ ] **PRE-01**: Operator can save the current state (profile, zone gains, transport target source, calibration values) as a named preset
- [ ] **PRE-02**: Operator can recall a preset; recall shows a full-screen confirm sheet ("Loading: NAME · Profile: SENSITIVE · Master: 75%") before applying
- [ ] **PRE-03**: Operator can rename and delete presets
- [ ] **PRE-04**: Active preset name is visible in the persistent header during a session
- [ ] **PRE-05**: Presets persist as atomic JSON files in `~/Library/Application Support/SoundTemple/Presets/` and survive restart

### Calibration & Service Mode

- [ ] **CAL-01**: Calibration mode plays a recognizable test signal through one zone at a time so the installer can verify wiring
- [ ] **CAL-02**: Per-channel install-time gain trim (dB offset) is editable in service mode and persisted per-install
- [ ] **CAL-03**: Service mode is reachable only via a long-press of the brand mark for 5 seconds followed by a 4-digit PIN
- [ ] **CAL-04**: Service mode hosts: ChannelTrimEditor, InterfacePicker, LogViewer, ContraindicationsEditor, MaxLoudnessEditor, BandCrossoverEditor, "last calibrated" date display
- [ ] **CAL-05**: A "last calibrated >90 days ago" prompt surfaces in the operator UI as a non-blocking reminder

### Visual Companion

- [ ] **VIS-01**: App emits OSC bundles at 60 Hz to `udp://localhost:9000` containing per-zone RMS, peak, master gain, profile, and FFT magnitude
- [ ] **VIS-02**: A separate visualizer process (Three.js or SwiftUI Metal — to be decided) renders an octagonal body-down luminance gradient with each ring pulsing on its zone's RMS
- [ ] **VIS-03**: If OSC stops emitting for >2 seconds, the visualizer drops to a calm baseline animation (graceful degradation)
- [ ] **VIS-04**: The visualizer crash never affects audio playback (separate process boundary verified)

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### AI Stem Separation

- **STM-01**: App pre-processes a queued track with htdemucs-class stem separation in the background
- **STM-02**: Operator can manually assign stems (vocals/drums/bass/other) to specific zones in the channel strips
- **STM-03**: Stems crossfade in over the band-routed audio when ready

### iPad Operator Remote

- **IPD-01**: iPad app mirrors operator UI and controls the Mac mini over OSC
- **IPD-02**: Operator can run a session from anywhere in the venue using the iPad

### Session Arc Automation

- **ARC-01**: Operator can author a multi-segment session arc (Settle → Build → Peak → Release → Integration) with per-segment master and zone curves
- **ARC-02**: Operator can override the arc at any moment without breaking continuity

### Now-Playing & Source Awareness

- **MET-01**: Operator UI shows the now-playing track title and artist when the source app exposes it (MediaRemote framework, best-effort)
- **MET-02**: Silence detection auto-pauses the session if the source is silent for >30 seconds

### Pre-Show Audition

- **AUD-01**: Operator can audition a song through headphones before pushing to the bed
- **AUD-02**: Audition mode does not engage the transducers

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| Per-zone EQ knobs | The band split IS the EQ; exposing EQ pushes operators toward engineer-mode and breaks the "as little design as possible" principle (Rams) |
| Effects rack (reverb, delay, distortion) | Source music already has its own production; layering effects fights the artist's intent and complicates the safety surface |
| Beat detection / auto-mixing | The operator IS the curator; auto-mixing produces uncanny results and removes the human element |
| In-app music library / playlist | The source app (Spotify, etc.) IS the library; we are an audio router, not a media player |
| iPad as the primary brain (no Mac) | iOS sandbox blocks Spotify/Apple Music capture |
| Browser as production engine | `getDisplayMedia` audio is fragile and per-session; web is for design-prototype only |
| Real-time stem separation in v1 | htdemucs needs 2–6 s lookahead; pushed to v2 with opportunistic background pass |
| Streaming SDK integrations (Spotify, Apple Music API) | System-audio capture is universal and avoids per-service auth/contract risk |
| Cloud sync / multi-venue / accounts | Single-venue product; cloud at runtime adds failure modes for zero gain |
| App Store distribution | Sandbox breaks ScreenCaptureKit + LaunchAgent; Developer ID notarized build only |
| Voice control / AI session curation | Speculative; no operator demand; would require always-on mic and extensive ML |
| Real-time analytics dashboard / engineer view | Not a hands-on-the-mixer product; operator needs one screen, not three |
| Login accounts / per-user permissions | Single-venue, staff-shared install — accounts add cognitive load |
| Bluetooth as audio source | Latency and reliability are not acceptable for a haptic experience |

## Traceability

Each v1 requirement maps to exactly one phase. See ROADMAP.md for full phase definitions.

| Requirement | Phase | Status |
|-------------|-------|--------|
| KSK-01 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-02 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-03 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-04 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-05 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-06 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-07 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| KSK-08 | Phase 0: Project Skeleton & Kiosk Shell | Pending |
| OUT-01 | Phase 1: Audio Output Path | Pending |
| OUT-02 | Phase 1: Audio Output Path | Pending |
| OUT-03 | Phase 1: Audio Output Path | Pending |
| OUT-04 | Phase 1: Audio Output Path | Pending |
| CAP-01 | Phase 2: Capture Source | Pending |
| CAP-02 | Phase 2: Capture Source | Pending |
| CAP-03 | Phase 2: Capture Source | Pending |
| CAP-04 | Phase 2: Capture Source | Pending |
| CAP-05 | Phase 2: Capture Source | Pending |
| DSP-01 | Phase 3: Band Split & Per-Zone Channels | Pending |
| DSP-02 | Phase 3: Band Split & Per-Zone Channels | Pending |
| DSP-03 | Phase 3: Band Split & Per-Zone Channels | Pending |
| DSP-04 | Phase 3: Band Split & Per-Zone Channels | Pending |
| UI-01 | Phase 4: Operator UI & Meters | Pending |
| UI-02 | Phase 4: Operator UI & Meters | Pending |
| UI-03 | Phase 4: Operator UI & Meters | Pending |
| UI-04 | Phase 4: Operator UI & Meters | Pending |
| UI-05 | Phase 4: Operator UI & Meters | Pending |
| UI-06 | Phase 5: Profiles, Limiters & Safety | Pending |
| UI-07 | Phase 4: Operator UI & Meters | Pending |
| SES-01 | Phase 5: Profiles, Limiters & Safety | Pending |
| SES-02 | Phase 4: Operator UI & Meters | Pending |
| SES-03 | Phase 5: Profiles, Limiters & Safety | Pending |
| SES-04 | Phase 4: Operator UI & Meters | Pending |
| SES-05 | Phase 5: Profiles, Limiters & Safety | Pending |
| SAF-01 | Phase 5: Profiles, Limiters & Safety | Pending |
| SAF-02 | Phase 5: Profiles, Limiters & Safety | Pending |
| SAF-03 | Phase 5: Profiles, Limiters & Safety | Pending |
| SAF-04 | Phase 5: Profiles, Limiters & Safety | Pending |
| PRE-01 | Phase 6: Presets & Service Mode | Pending |
| PRE-02 | Phase 6: Presets & Service Mode | Pending |
| PRE-03 | Phase 6: Presets & Service Mode | Pending |
| PRE-04 | Phase 6: Presets & Service Mode | Pending |
| PRE-05 | Phase 6: Presets & Service Mode | Pending |
| CAL-01 | Phase 6: Presets & Service Mode | Pending |
| CAL-02 | Phase 6: Presets & Service Mode | Pending |
| CAL-03 | Phase 6: Presets & Service Mode | Pending |
| CAL-04 | Phase 6: Presets & Service Mode | Pending |
| CAL-05 | Phase 6: Presets & Service Mode | Pending |
| VIS-01 | Phase 7: OSC Emission & Visual Companion | Pending |
| VIS-02 | Phase 7: OSC Emission & Visual Companion | Pending |
| VIS-03 | Phase 7: OSC Emission & Visual Companion | Pending |
| VIS-04 | Phase 7: OSC Emission & Visual Companion | Pending |

**Phase 8: Hardening & Install** introduces no new v1 requirement IDs — it re-verifies KSK-01..08, OUT-01..04, CAP-01..05, DSP-01..04, and SAF-01..04 under live venue conditions and gates opening night.

**Coverage:**
- v1 requirement IDs total: 51 (8 KSK + 4 OUT + 5 CAP + 4 DSP + 7 UI + 5 SES + 4 SAF + 5 PRE + 5 CAL + 4 VIS)
- Mapped to phases: 51 ✓
- Unmapped: 0 ✓
- Note: The original document text said "47 total" but the actual ID count is 51. Roadmapper used the actual IDs as the source of truth.

---
*Requirements defined: 2026-04-27*
*Last updated: 2026-04-27 — traceability populated by roadmapper, all 51 IDs mapped to phases 0-7 (Phase 8 is verification-only)*
