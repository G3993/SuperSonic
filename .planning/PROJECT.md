# SoundTemple

## What This Is

SoundTemple is a permanent five-channel haptic sound-bed installation being built for The School in Greenpoint, Brooklyn. Eight people lie around an octagonal bed with their feet pointed toward the center; bass-shaker transducers grouped into five body zones — head, heart, belly, root, and a shared central feet — let participants physically feel music in their body. The software takes any music in the world (system audio from Spotify / YouTube / Apple Music, or loaded files) and intelligently distributes it across the five zones so a group experiences a song as a shared somatic ritual rather than a passive listen.

## Core Value

A venue operator can pick *any song* and the room immediately feels right — the audio reaches the right body zones at the right intensity, every time, without manual mixing.

## Requirements

### Validated

<!-- Shipped and confirmed valuable. -->

(None yet — ship to validate)

### Active

<!-- Current scope. Building toward these. -->

- [ ] Capture system audio from any macOS source (Spotify, YouTube, Apple Music, browser, file)
- [ ] Decompose the captured stream into 5 mono channels using frequency-band routing (sub→feet, low→root, low-mid→belly, mid-high→heart, high→head)
- [ ] Output 5 mono channels to a pro audio interface (MOTU/RME/Focusrite class) driving five amplified transducer banks
- [ ] Touch-first operator UI for venue staff at The School: pick song, set session parameters, hit play, ride levels live
- [ ] Save and recall named sessions/presets (e.g., "Sensitive seniors evening", "High-intensity Friday")
- [ ] Audience-type intensity profiles that scale per-zone gain (sensitive / standard / intense)
- [ ] Master level + per-zone level + per-zone mute/solo
- [ ] Visual companion on a separate display, OSC-driven, showing the live spectral distribution as ambient 3D scene
- [ ] Calibration tooling — verify each transducer is wired to the right channel and gain is matched
- [ ] Operate as a kiosk — boot to the operator UI, no system chrome, recoverable from power cycle

### Out of Scope

<!-- Explicit boundaries. Includes reasoning to prevent re-adding. -->

- iPad as the primary brain — iOS sandbox blocks Spotify/Apple Music capture; iPad can only serve as a UI head talking to a Mac
- Browser as the production audio engine — `getDisplayMedia` audio is fragile, requires per-session re-share, and breaks across browsers; the current HTML prototype stays as a visual reference only
- Real-time, full-quality stem separation in v1 — htdemucs-class models need ~2–6s lookahead; v1 uses frequency bands only, and stem separation is a v2 feature with rolling lookahead + crossfade
- Streaming-service integrations (Spotify SDK, Apple Music API) — system audio capture is platform-agnostic and avoids per-service auth/contract risk
- Cloud dependency at runtime — the venue installation must work without internet; any AI inference happens locally on the Mac
- Multi-venue cloud sync, accounts, user-generated content — single-venue product for now

## Context

**The space:** The School, Greenpoint, Brooklyn — a high-craft Brooklyn venue. The installation must match that design sensibility (quiet, considered, not gimmicky).

**The audience:** Up to eight people per session. Could be calm/sensitive (older adults, post-yoga) or high-energy (Friday-night jazz). Operator dials the experience for the room.

**The lineage:** Sound bath / vibroacoustic therapy / Subpac. Unlike a vibroacoustic chair, this is a *shared* experience — the central feet transducer literally connects everyone to one shared low-end pulse.

**Prior art the user has built:** A 5-track Ableton session with manually-prepared multi-track stems per song. SoundTemple replaces that workflow with real-time decomposition of any song.

**Existing artifact:** Working HTML/Web Audio prototype at `prototype-v1.html` (copied from `~/Desktop/sound-bed-controller-v1.html`). Octagon UI, per-zone synthesis, master analyser visualizer that pulses each ring by spectral band, MIDI output, grayscale Apple-aesthetic, click-to-fire layers, hover tooltips, mute/solo. Used as visual reference and design contract for the native build.

**Platform research (already done — agent dispatched 2026-04-25):**
- v1 (3-month): macOS native — Swift + AVAudioEngine + ScreenCaptureKit (system audio capture, macOS 13+) + Core Audio multi-channel routing on a Mac mini, touch monitor for the operator.
- v2 (production hardening): Hybrid — JUCE/C++ audio core + iPad operator UI over OSC + separate display running Three.js or Unreal for visuals.
- Stem separation: not real-time-safe; v2 feature with opportunistic background pass.

## Constraints

- **Platform:** macOS (Mac mini M-series) — required for ScreenCaptureKit system audio capture, mature Core Audio multi-out, and CoreML/MPS for any local AI work.
- **Hardware:** Pro audio interface with ≥5 mono outputs (MOTU UltraLite mk5, RME Babyface Pro, or Focusrite Scarlett 18i20). Five mono amplifiers driving bass-shaker transducers (Dayton Audio BST-1 / Earthquake / Clark Synthesis class). Touch monitor (27"+) for operator UI. Optional second display for visuals.
- **Reliability:** Must run unattended for hours during sessions. Boot-to-app, recoverable from power cycle. No crashes during a session.
- **Operability:** Must be usable by venue staff with under 15 minutes of training.
- **Aesthetic:** Apple HIG + Dieter Rams' 10 principles of good design. Quiet, honest, long-lasting, "as little design as possible." This is a sellable Apple-grade installation, not a maker prototype.
- **Privacy:** No telemetry, no cloud during a session, no user data leaves the box.
- **Hidden hardware:** Only the bed and the screen(s) are visible. Audio interface, amps, Mac mini live in concealed rack.

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| macOS native (Swift + ScreenCaptureKit + Core Audio) for v1 | Only platform that solves system audio capture cleanly without kernel extensions or per-session sharing | — Pending |
| Frequency-band routing for v1, stem separation deferred to v2 | Real-time stem separation has 2-6s latency; bands ship in weeks and sound great for haptics | — Pending |
| Touch monitor on Mac mini for v1 operator UI; iPad-as-remote in v2 | iPad can't capture system audio; pure macOS in v1 keeps the stack tight | — Pending |
| HTML prototype kept as visual reference, NOT shipped as production | `getDisplayMedia` is too fragile; web is for design exploration only | — Pending |
| Design language: Apple HIG + Dieter Rams 10 principles | Permanent installation in a high-craft Brooklyn venue; the object must feel inevitable | — Pending |
| Single-venue product (The School) for v1; no multi-tenant / cloud | Reduces scope dramatically; venue-installed kiosk is the right shape | — Pending |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**After each phase transition** (via `/gsd-transition`):
1. Requirements invalidated? → Move to Out of Scope with reason
2. Requirements validated? → Move to Validated with phase reference
3. New requirements emerged? → Add to Active
4. Decisions to log? → Add to Key Decisions
5. "What This Is" still accurate? → Update if drifted

**After each milestone** (via `/gsd-complete-milestone`):
1. Full review of all sections
2. Core Value check — still the right priority?
3. Audit Out of Scope — reasons still valid?
4. Update Context with current state

---
*Last updated: 2026-04-27 after initialization*
