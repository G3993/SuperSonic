# SoundTemple

## What This Is

SoundTemple is a macOS app — a spatial audio controller for a custom 5-zone haptic speaker. The hardware is an octagonal wood sound bed at The School in Greenpoint, Brooklyn; eight people lie around it and feel music in their body via bass-shaker transducers grouped into five body zones (head, heart, belly, root, feet). The app is the brain that drives it: pick any source (Spotify, YouTube, local file), it intelligently distributes the audio across the 5 zones via frequency-band routing, and outputs 5 mono channels to whatever multi-output audio interface is plugged in.

Think Sonos's controller app, or Dolby Atmos Renderer — but for a one-off custom speaker.

## Core Value

A person sitting at a Mac can play *any audio* and have it instantly distributed across the 5 zones of the bed in a way that feels right in the body.

## Requirements

### Validated

(None yet — ship to validate)

### Active (v1 — software-only audio controller)

- [ ] Open as a normal macOS app (no kiosk, no LaunchAgent, no notarization for now)
- [ ] Source: pick a local audio file OR system audio via ScreenCaptureKit
- [ ] Output: pick any Core Audio device with ≥5 channels
- [ ] Channel map: Head=1, Heart=2, Belly=3, Root=4, Feet=5 (editable)
- [ ] 5-band crossover routing (sub→Feet, low→Root, low-mid→Belly, mid-high→Heart, high→Head)
- [ ] Master fader + per-zone fader + per-zone mute + meters
- [ ] Octagon visualizer pulses to per-zone spectral energy (port of HTML prototype design)
- [ ] Save/recall named scenes (zone gains + crossover frequencies + trims)
- [ ] Per-zone polarity flip + dB trim — for fixing wiring without re-cabling
- [ ] Panic stop (single button, fade-to-silence over 1.5 s)

### Out of Scope (v1 — moved to v2/v3 milestones)

| Feature | Why deferred | Future milestone |
|---|---|---|
| Kiosk shell, LaunchAgent, notarization | Not needed until venue install with operator staff | v2 (venue install) |
| Audience profiles + contraindications card + safety governor | Wellness/spa features for paying guest sessions | v2 (venue install) |
| Service mode + PIN | Operator-staff feature | v2 (venue install) |
| iPad operator remote over OSC | The Mac IS the controller for v1 | v2 (venue install) |
| OSC + 3D visual companion | Add when there's a second screen | v2 (venue install) |
| AI stem separation (vocals→head, bass→feet) | Real-time stem sep is borderline; band split sounds great first | v3 (intelligence) |
| Time-based scene automation (sweep audio along the body) | Compelling but post-MVP | v3 (intelligence) |
| Streaming SDK integrations (Spotify SDK, Apple Music API) | System-audio capture is universal and avoids per-service contract risk | Anti-feature |
| Per-zone EQ knobs | The band split IS the EQ; explicit EQ pushes operators toward engineer-mode | Anti-feature |
| In-app music library | The source app (Spotify, etc.) is the library; we are a router | Anti-feature |

## Context

**The hardware (already being built — NOT our scope):** Octagonal wood sound bed currently being assembled at The School. Eight-person capacity. Transducers in 5 zones — HEAD/HEART/BELLY/ROOT outer rings × 8 dots each (32 transducers) and FEET = 1 central transducer. Driven by 5 mono amps fed by a multi-out audio interface (MOTU UltraLite mk5 class).

**The space:** The School, Greenpoint, Brooklyn. High-craft Brooklyn loft.

**Reference products in the same lineage:**
- **Sonos S2 controller app** — pick a source, control per-room volume; the "speaker is the speaker, the app is the brain" pattern.
- **Dolby Atmos Renderer** — routes audio to fixed speaker positions in a calibrated room; the per-zone routing model.
- **Apple Logic Pro Spatial Audio** — per-track positional mixing (relevant for v3 stem assignment).
- **Reaper / Ableton multi-out** — generic multi-channel audio router; the DAW-grade reliability bar.
- **Dirac Live** — calibration software for installed speaker systems (relevant for v1 trim+polarity).

**Prior art (user):** A 5-track Ableton session with manually-prepared multi-stem songs. SoundTemple replaces that workflow with real-time 5-channel decomposition of any source.

**Existing artifact:** Working HTML/Web Audio prototype at `prototype-v1.html` — octagon UI, per-zone synthesis, master analyser visualizer, MIDI output, grayscale Apple-aesthetic. **v1 ports this design language to a real native Swift app driving real audio.** The prototype IS the v1 visual contract.

## Constraints

- **Platform:** macOS 14.4+ on Apple silicon. System audio capture requires ScreenCaptureKit (macOS 13+).
- **Hardware:** Multi-out audio interface (anything Core Audio sees) — pick from operator UI, never hardcoded.
- **Aesthetic:** Apple HIG + Dieter Rams' 10 principles. The HTML prototype's grayscale-monochrome design language is the v1 contract.
- **Privacy:** No telemetry, no cloud, no user data leaves the box.

## Key Decisions

| Decision | Rationale | Outcome |
|---|---|---|
| macOS-native Swift, not Web/Electron | Need real Core Audio multi-out + ScreenCaptureKit; web is fragile for production audio routing | — Pending |
| Frequency-band routing for v1; AI stem separation v3 | Real-time stem sep needs 2–6 s lookahead; band split is zero-latency and sounds great for haptics | — Pending |
| Normal macOS app, NOT kiosk for v1 | Premature kiosk hardening blocks "play music today"; venue-install hardening is v2 | — Pending |
| Prototype's grayscale Apple-style design IS the v1 UI contract | Already iterated; already feels right; the SwiftUI port is implementation, not redesign | — Pending |
| Re-scoped: 51 reqs → 15 reqs; 9 phases → 3 phases | Earlier scope conflated "speaker controller app" with "venue-installation product"; the speaker exists, the app drives it | ✓ Done |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**v1 (current milestone):** software-only audio controller — Phases 1–3.
**v2 (next milestone):** venue install — kiosk shell, audience profiles, service mode, OSC visualizer, iPad remote.
**v3 (future):** intelligence — AI stem separation, scene automation, multi-bed.

---
*Last updated: 2026-04-27 after re-scoping from venue-installation product to spatial audio controller app*
