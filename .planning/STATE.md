# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-04-27)

**Core value:** A venue operator can pick *any song* and the room immediately feels right — the audio reaches the right body zones at the right intensity, every time, without manual mixing.
**Current focus:** Phase 0 — Project Skeleton & Kiosk Shell

## Current Position

Phase: 0 of 8 (Project Skeleton & Kiosk Shell)
Plan: — (no plans created yet)
Status: Ready to plan
Last activity: 2026-04-27 — Roadmap created (9 phases, 51 requirement IDs mapped)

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

**Recent Trend:**
- Last 5 plans: —
- Trend: — (no execution history yet)

*Updated after each plan completion*

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- macOS native (Swift + ScreenCaptureKit + Core Audio) for v1 — locked
- Frequency-band routing for v1, stem separation deferred to v2 — locked
- Touch monitor on Mac mini for v1 operator UI; iPad-as-remote in v2 — locked
- Single-venue product (The School) for v1; no multi-tenant / cloud — locked
- Design language: Apple HIG + Dieter Rams 10 principles — locked

### Pending Todos

None yet.

### Blockers/Concerns

- **Hardware procurement is critical-path** — Mac mini M-series, MOTU UltraLite mk5, 27"+ touch monitor, one transducer + amp, and Apple Developer Program membership must be ordered before Phase 0 execution begins. Mac mini + touch monitor needed by mid-Phase 0.
- **Transducer model not yet selected** (Dayton BST-1 vs. Earthquake Q10B vs. Clark Synthesis class) — blocks final tuning of Phase 5 limiter ceilings; defer the choice until late Phase 4 or early Phase 5.
- **Venue electrical environment unknown** — single AC circuit availability, ground reference, HVAC noise floor at the bed location are pending the venue build; document install-runbook requirements early so the venue build accommodates them (Phase 8 concern).
- **macOS revision pin** — recommend 15.1+; specific patch number to freeze should be re-verified against Apple release notes the week of provisioning.
- **Phases 5, 7, 8 flagged for `/gsd-research-phase` at start** — see ROADMAP.md research flags.

## Session Continuity

Last session: 2026-04-27 — Roadmap created
Stopped at: ROADMAP.md and STATE.md written; REQUIREMENTS.md traceability updated
Resume file: None
