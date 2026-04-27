# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-04-27, re-scoped)

**Core value:** A person sitting at a Mac can play any audio and have it instantly distributed across the 5 zones of the bed in a way that feels right in the body.
**Current focus:** Phase 1 — Audio Engine

## Current Position

Phase: 1 of 3 (Audio Engine)
Plan: — (no plans created yet)
Status: Ready to plan
Last activity: 2026-04-27 — Re-scoped from venue-installation product (9 phases) to spatial audio controller app (3 phases)

Progress: [░░░░░░░░░░] 0%

## Performance Metrics

**Velocity:**
- Total plans completed: 0
- Average duration: —
- Total execution time: —

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| - | - | - | - |

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table. Recent decisions affecting current work:

- macOS native Swift (AVAudioEngine + ScreenCaptureKit + Core Audio HAL channelMap) — locked
- Frequency-band routing for v1; AI stem separation v3 — locked
- Normal macOS app for v1; venue kiosk hardening v2 — locked
- HTML prototype's grayscale Apple-style design IS the v1 UI contract — locked
- 51 reqs / 9 phases collapsed to 15 reqs / 3 phases on 2026-04-27 — locked

### Pending Todos

None.

### Blockers/Concerns

None blocking. The hardware (audio interface, amps, bed) exists or is being built independently — software development proceeds without waiting on it. Phase 1 success criteria are testable on any Mac with any multi-out interface (or even an Aggregate Device on built-in audio for software-only validation).

### Archived

- `.planning/_archived/v0-venue-kiosk-scope/` — 4 plans for the original venue-kiosk Phase 0 (Xcode skeleton, kiosk shell, LaunchAgent, sign/notarize). Preserved for v2 (venue install milestone) when those concerns become relevant again.

## Session Continuity

Last session: 2026-04-27 — Re-scoped to lean v1 (spatial audio controller, not venue install)
Stopped at: Three core docs (PROJECT, REQUIREMENTS, ROADMAP) rewritten; ready to plan Phase 1
Resume file: None
