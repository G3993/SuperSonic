# Feature Research

**Domain:** Permanent 5-channel haptic sound-bed installation for group sessions (venue-installed kiosk operated by trained staff)
**Researched:** 2026-04-25
**Confidence:** HIGH for table stakes (cross-confirmed by spa-audio, sound-bath, vibroacoustic, and DJ-controller domains); MEDIUM for safety thresholds (vibroacoustic safety lit is consistent on contraindications, less consistent on amplitude limits for shared-bed group use); HIGH for anti-features (the failure modes are well-documented across adjacent products).

> **Reading guide.** Categories below — Audio Source, Session Setup, Live Operator, Presets, Calibration, Visual Companion, Audience Profiles, Safety/Limiter, Reliability — are organized so the roadmap can lift each as a phase or sub-phase. Every feature carries complexity (S/M/L), a Rams-principle tag where it expresses "as little design as possible," and dependencies on other features. The deferred (v2) list at the end is an enforcement boundary — every "should we add X" question for v1 should be checked against the anti-features table first.

---

## Domain Synthesis: What This Product Actually Is

After surveying adjacent categories, SoundTemple sits at the intersection of four product lineages, and inherits feature expectations from each:

| Lineage | What SoundTemple inherits | What SoundTemple rejects |
|---------|---------------------------|--------------------------|
| **Vibroacoustic therapy beds** (Zenthesia, inHarmony, Vibroacoustic Solutions) | Transducer placement geometry, modular zone concept, contraindication safety story, FDA Class I-style health framing | Single-user chair format, prescriptive medical UI, "preset programs only" library lock-in |
| **Sound-bath / wellness facilitation** (in-person practice) | Build / peak / release session arc, "facilitator rides the room," intentional silence, group-as-organism mindset | Acoustic instruments only (we want any music), facilitator improvisation only (we want repeatable presets) |
| **DJ / live-performance controllers** (Pioneer, Reloop) | Per-channel level + mute + solo, master, large meters, predictable instant response, "ride it live" interaction | EQ knobs everywhere, effects racks, beatmatching, library management bloat |
| **Wellness wearables** (Apollo Neuro, Sensate, Subpac, Woojer) | Intensity profiles ("Calm Vibe at 35%, 30 min"), tolerance-based intensity scaling, FDA Class I framing, simple mode names | App-as-content-store, social features, subscription content, single-user wearable framing |
| **Spa multi-zone audio** (ProAcoustics, Cambridge sound masking) | One-button preset recall, kiosk lock-down, scheduler/timer, auto-off, memory of preferred levels | Multi-room paging, BGM routing complexity, treatment-room privacy isolation (we are *one* room) |
| **AV control kiosks** (Yamaha ProVisionaire Touch Kiosk, AMX/Crestron) | Lock-down so staff cannot break it, simple tablet-style layout, distributable single-screen control | Programmer-only configuration, expensive site-licensed control surfaces |

The shape that emerges: **a one-room professional installation operated by trained-but-non-expert venue staff, that any guest's first impression should read as "object" not "computer."** The operator controls feel like a high-end audio interface (LR meters, faders, presets) but the *interaction model* is closer to a spa system (pick the session, hit play, the room takes care of itself).

---

## Feature Landscape

### Table Stakes (Operator cannot run a session without these)

These features are non-negotiable for a v1 that staff at The School can put in front of paying guests. Missing any of these means the operator either cannot run a session, or the session fails in front of guests.

| # | Feature | Category | Why Table-Stakes | Complexity | Rams |
|---|---------|----------|------------------|------------|------|
| T1 | **Capture system audio** (Spotify / YouTube / Apple Music / browser / file) | Audio Source | The Core Value sentence in PROJECT.md is literally "operator can pick *any song*." Without system-audio capture, we are back to pre-built stems, which is the workflow this product replaces. | L | Honest |
| T2 | **5-channel mono output to pro audio interface** (head, heart, belly, root, feet) | Audio Output | The bed has 5 transducer banks. The product does not exist without driving them with the right channel mapping. | M | Useful |
| T3 | **Frequency-band routing** (sub→feet, low→root, low-mid→belly, mid-high→heart, high→head) | Audio Engine | This is the magic. Without this, the operator would have to manually mix each song. Bands deliver "any song feels right" with zero per-song work. | M | Innovative |
| T4 | **Master level** (single big knob/fader) | Live Operator | The room temperature varies by audience and song. The operator must be able to pull everything down or push everything up *immediately*, without thinking. | S | As-little |
| T5 | **Per-zone level** (5 channel faders) | Live Operator | Some songs over-hit a zone (e.g., bassy track buries the feet). The operator must be able to tame any one zone without re-EQing the source. | S | Useful |
| T6 | **Per-zone mute** | Live Operator | Calibration, troubleshooting, and "this song doesn't need feet" all require mute. Inherited from every mixing console ever made. | S | Useful |
| T7 | **Big visible level meters per zone** | Live Operator | The operator needs to *see* what each zone is doing without staring at the bed. Especially critical for the haptic bed where the operator is the only person standing — guests are lying down. | S | Understandable |
| T8 | **Play / Pause / Stop transport** | Live Operator | The operator needs to start a session, pause for a guest issue, and end cleanly. Captured-from-system means we cannot truly pause the source — but we can mute the bed instantly, which is the operationally meaningful "pause." | S | Useful |
| T9 | **Audience-type intensity profile picker** (Sensitive / Standard / Intense) | Session Setup | PROJECT.md `Active` requirement. This is the single feature that makes the same hardware work for "sensitive seniors evening" and "high-intensity Friday." Scales per-zone gain ceilings, *not* the master. See Audience Profile section below for the model. | M | Useful |
| T10 | **Save / recall named session preset** | Presets | Without this, every session requires the operator to dial in volumes from scratch. With this, the operator picks "Sensitive Seniors" or "Friday Jazz," and the levels are right. | M | Useful |
| T11 | **Channel calibration / wiring verification mode** | Calibration | The operator must be able to verify that channel 1 is *actually* driving the head zone (not heart) before opening the doors. One miswired session ends in a weird, embarrassing experience. Standard pro-audio practice (pink noise per channel). | M | Honest |
| T12 | **Per-channel polarity / gain trim** (set-once during install) | Calibration | Transducers have manufacturing variance. Without per-channel trim, one head transducer being 2 dB hot ruins symmetry. Set during install, locked behind a "service" gesture, never touched by operator. | S | Long-lasting |
| T13 | **Hearing-safety limiter (peak + RMS)** on every zone before the amplifier | Safety | A 5-channel transducer rig will absolutely make a horrible, dangerous noise on a clipped or accidentally-100%-volume signal. A brick-wall limiter per channel is non-negotiable for a venue product. See Safety section. | M | Honest |
| T14 | **Boot-to-app kiosk behavior** (no Finder, no menu bar, no system chrome visible to guests) | Reliability | Guests will see the screen. If they see Finder, the spell breaks. Standard kiosk pattern (see Yamaha ProVisionaire Touch Kiosk for the established convention). | M | Unobtrusive |
| T15 | **Session timer / elapsed time display** | Live Operator | Sound-bath sessions are time-bounded (typically 30–60 min). The operator must know where they are in the arc. Inherited from sound-bath facilitation practice. | S | Useful |
| T16 | **Quiet single-touch "panic stop"** that fades all zones to silence over ~1.5 s | Safety | If something goes wrong (guest distress, hardware fault, sudden harshness), the operator must be able to silence the bed without it being perceived as a crash. Hard-cut would startle guests; a calm fade is the right shape. | S | Honest |
| T17 | **Recoverable from power cycle** — kiosk reboots straight back to the operator UI in known-good state | Reliability | Permanent install, sometimes power-cycled by venue cleaners. A boot that requires a human to "click through" is a broken install. | M | Long-lasting |
| T18 | **No-internet operation** | Reliability | PROJECT.md constraint. The bed must work during a venue Wi-Fi outage. No cloud calls in the audio path. | S | Honest |

### Differentiators (What makes SoundTemple feel like an Apple-grade installation, not a maker rig)

These are not strictly required to *run* a session, but they are what move the product from "cool prototype on a Mac" to "permanent installation that feels inevitable." Each one expresses the Apple HIG / Rams aesthetic codified in PROJECT.md.

| # | Feature | Category | Value Proposition | Complexity | Rams |
|---|---------|----------|-------------------|------------|------|
| D1 | **Visual companion display** (separate screen, OSC-driven, ambient 3D scene that pulses with the spectral distribution) | Visual Companion | The guests' eyes need somewhere to rest if they want to keep them open. Inherited from the prototype's analyser-driven ring pulses. Done well, this is the single most photographed object in the room. PROJECT.md `Active`. | L | Aesthetic |
| D2 | **One-screen operator UI** — everything an operator needs is on a single touch-monitor screen, no scrolling, no tabs, no settings drawer to lose them in | Live Operator | Yamaha ProVisionaire Touch Kiosk explicitly recommends "essential parameters in a single tablet display screen to allow inexperienced users to operate sound systems without stress or errors." Aligned with Rams principle 10 (as little design as possible). | M | As-little |
| D3 | **Spectral-distribution display** showing how the *current* song is being routed across the 5 zones, in real time | Live Operator | Lets the operator *see* whether a song translates well to haptics before guests notice. If the spectral display is dark on feet, the operator knows to push feet up — without trial-and-error on the room. The prototype already does this for synthetic triggers; production version reads the captured stream's FFT. | M | Honest |
| D4 | **Zone-character labels everywhere** (Head 2.5 kHz+, Heart 700 Hz–2.5 kHz, Belly 220–700 Hz, Root 90–220 Hz, Feet 20–90 Hz) | Live Operator | Operators don't think in Hz. They think in body zones. Every UI affordance refers to the body zone first; the frequency is the secondary, smaller label. Inherited directly from the prototype's RINGS table. | S | Understandable |
| D5 | **Pre-show "audition" mode** — operator can solo a zone and hear/feel it without guests in the room, then store the level | Calibration | Standard sound-engineering practice. Lets the operator dial in *this song on this room tonight* before doors open. A small "lobby" pad for testing a song against the bed before going live. | S | Useful |
| D6 | **Per-song zone-balance override** — operator can manually push one or two zones up/down for a song that's "thin in the belly" | Live Operator | Frequency bands are great as defaults but every song has personality. The operator needs an override that doesn't require thinking in EQ. Solution: post-band-split per-zone trim (already covered by T5 faders) plus the ability to *save* that trim onto the song or session preset. | M | Useful |
| D7 | **"Now playing" surfaced from the captured stream** (track title + artist via system-audio metadata, MediaRemote framework on macOS) | Live Operator | The operator sees the same track info they'd see in the macOS Now Playing menu — bridging the captured-from-system reality to the operator UI. Helps the operator anchor "what is this song" without alt-tabbing to Spotify. | M | Useful |
| D8 | **Subtle haptic-friendly silence detection** — when the source is silent for >X seconds, the bed visibly fades to rest (no rumble from compressed-stream noise floor) | Audio Engine | Captured streams have a noise floor. Without silence detection, the bed develops a permanent low rumble that breaks the magic during quiet passages. Standard noise-gate pattern, applied per-zone. | S | Honest |
| D9 | **Time-based session arc presets** ("30-min calm — slow build, soft peak, long release") that automate the master curve | Session Setup | Inherited from sound-bath facilitator practice — every session has build / peak / release. We give the operator the option of *automating* the master curve so they can focus on the room instead of the master fader. Crucially, the operator can override the curve at any moment. See Session Arc Model below. | M | Innovative |
| D10 | **"How does this song land on the bed" preview** — drag-drop a file or paste a track name into a small audition slot, see the spectral fingerprint mapped onto the zone diagram before committing it to the live output | Session Setup | Adjacent to D5 but specifically for *new music* the operator hasn't run before. Helps the operator screen songs that won't translate (e.g., a sparse acoustic track with no low end). | M | Useful |
| D11 | **Per-zone gain ceiling tied to audience profile** — the limiter ceiling moves down for "Sensitive," up for "Intense," visible as a translucent cap line on the zone meter | Safety + Visual | Makes the safety story visible. The operator can *see* how high they are pushing relative to the ceiling for the chosen audience. Doubles as guest-comfort signal: "I am at 70% of Sensitive ceiling" is meaningful. | M | Honest |
| D12 | **Fade-in / fade-out on session start and end** — bed never starts or ends abruptly | Live Operator | A bed that hard-cuts in or out is jarring. Sound-bath facilitator literature is consistent: silence is integration, transitions matter. ~3–5 s fades on start and end. | S | Aesthetic |
| D13 | **Persistent on-screen "session active" status visible from across the room** (small dot, system-green when audible, dimmed when paused) | Live Operator | A second member of venue staff (host, door person) needs to glance at the screen and know the room state. Inherited from the prototype's MIDI-status pulse. | S | Understandable |
| D14 | **Single-screen channel test sequence** for the install team — "test head / test heart / test belly / test root / test feet" with auto-advance and pass/fail tap | Calibration | Reduces the install/recovery time when a transducer or amp is replaced. The operator never sees this; install staff do. | S | Long-lasting |
| D15 | **Service mode hidden behind a deliberate gesture** (e.g., long-press the brand mark for 5 s, enter PIN) — exposes calibration trims, audio interface re-routing, kiosk-exit | Reliability | Operators must not be able to break the install by tapping around. Hidden service door is the standard kiosk pattern. | S | Unobtrusive |
| D16 | **Logs to disk** — every session start/end, every preset load, every limiter hit, every audio-engine error, with rolling retention | Reliability | When the venue calls "it sounded weird Saturday," we need a log. Critical for a permanent install with no on-site engineer. | S | Honest |

### Anti-Features (Things we'll be tempted to build that hurt the experience)

These are features that *will* be requested — by venue staff, by founders' friends, by the operator after one frustrating session — and that we should refuse to build, with the documented reason and the better alternative.

| # | Anti-Feature | Why Tempting | Why It Hurts | What To Do Instead |
|---|--------------|--------------|--------------|--------------------|
| A1 | **Per-zone 3-band EQ knobs** (low/mid/high on each of the 5 channels) | Mixing-console muscle memory — "every channel has an EQ" | Adds 15 knobs to a UI that should have 5 faders. Operators are not engineers; they will twist EQ to "fix" tracks and produce worse results than the band-split defaults. Encourages tinkering and decision fatigue. Violates "as little design as possible." | Per-zone level only (T5). The frequency split *is* the EQ. If a song needs different EQ, it needs a different band-split preset (D9-style audience profile) — not knob-twiddling. |
| A2 | **Library / file management UI** (browse music, build playlists, drag-drop song collections in-app) | "We need a music browser" feels obvious | Reinvents Spotify / Apple Music / Finder, badly. The Core Value is *we capture from any source* — building a library inside the app contradicts the captured-system architecture. Becomes a perpetual maintenance headache (folder watching, metadata, art). | The source app *is* the library. The operator opens Spotify, picks a track, hits play. Our app shows what's playing (D7) and processes the audio. |
| A3 | **Streaming service integrations** (Spotify SDK, Apple Music API, YouTube Music Premium tokens) | "Let's just integrate Spotify directly" feels cleaner than capturing system audio | Each integration has per-service auth, rate limits, ToS risks, and forces the venue to maintain logins. PROJECT.md already explicitly out-of-scopes this. System-audio capture is platform-agnostic and works for *any* current and future streaming service. | Stay with system-audio capture. The operator handles auth in the source app. |
| A4 | **Multi-tenant accounts / cloud sync of presets** | "What if another venue wants this someday?" | Drags in user model, auth, sync-conflict resolution, GDPR, cloud bills, and uptime — for a single-venue product that PROJECT.md explicitly scopes to The School. Multi-venue is a v3 story, not a v1 distraction. | Single-venue, all state local on the Mac. Backup = Time Machine. |
| A5 | **Social features** (share session, post to social, "guest playlist requests") | "Wouldn't it be cool if guests could vote on the next song" | Turns a contemplative shared ritual into a phone-out, attention-fragmenting experience. Anti-thetical to the lying-down, eyes-closed group somatic ritual. | Guests put phones away. The operator picks the music. The room is the experience. |
| A6 | **In-app stem separation in v1** (real-time htdemucs-class isolation of vocals/drums/bass/other) | "Let's split each song into stems and route stems to zones — pure!" | PROJECT.md already deferred this — htdemucs needs ~2–6 s lookahead and there is no real-time-safe model in 2026. Trying to ship it in v1 means missing the ship date. The frequency-band approach sounds great for haptics; users have no expectation either way. | Frequency-band routing for v1. Stem separation as opportunistic background pre-process for repeat songs in v2 (per STACK.md). |
| A7 | **"AI-curated session"** (LLM picks the next song, generates ambient pad, auto-mixes) | Easy to imagine a generative demo | The operator's *judgment about the room* is the value here. A facilitator reads the room and picks accordingly. An LLM cannot read the room. Ships a worse experience and an unpredictable one. | Operator picks. We make their picks land well. |
| A8 | **Effects rack** (reverb, delay, modulation per channel) | DAW muscle memory | Adds latency, adds complexity, and turns the operator into a sound designer. The bed *is* the effect — the body is the reverb chamber. | None. If a song needs reverb, it has reverb already in the source. |
| A9 | **Generic "scenes" / cue-list automation** (program-time automation of all parameters across a session) | Theatre / show-control mindset | Over-engineers for our case. We have ~5 parameters. Time-based session arc (D9) covers the legitimate automation need. Anything more becomes a programming environment for venue staff to maintain. | D9 session-arc presets cover this with a much smaller surface. |
| A10 | **Built-in music player** (load files, manage queue, gapless playback, crossfade between tracks) | "Why not give them a player too?" | Same as A2 — duplicates the source app, badly. Captured-from-system means we never need to know about *next* song or *previous* song; that lives in Spotify/the file player. | The source app is the player. We process audio. |
| A11 | **Multi-display channel-strip mode** (operator UI on the touch monitor, "engineer view" on a second screen) | "More displays = more pro" | Splits the operator's attention. Single-screen is the principle (D2). The visual companion screen (D1) is for *guests*, not the operator. | One screen for operator, one for guests. |
| A12 | **User accounts inside the venue** (different staff log in with different presets, "Sarah's presets vs. Mike's presets") | "What if staff have personal styles?" | Adds login friction to a kiosk where *anyone working that night* needs instant access. Real venue ops are shift-based; staff cannot be locked out of presets because they forgot their PIN. | All presets are venue-shared. Edits require service mode (D15). |
| A13 | **Real-time analytics dashboard** ("how many sessions ran this month, average peak loudness…") | Data is fun | Nobody at The School will look at it on a recurring basis. Logs to disk (D16) cover the diagnostic case. If founders want monthly stats, they can read the logs. | Logs to disk + a manual log-export for monthly review. |
| A14 | **Phone/tablet remote control for the operator** (iPad-as-remote in v1) | Convenient for the operator to walk around | PROJECT.md already deferred. Adds OSC bridge complexity, network reliability surface, second device maintenance — for a v1 where the operator stands at the touch monitor anyway. v2 feature once iPad-remote is justified. | Touch monitor at the operator station for v1. |
| A15 | **Adjustable frequency-band crossover points exposed in the UI** (drag the crossover between Belly and Heart) | Audio engineers will want this | Operators are not engineers. Wrong crossovers will produce a bad room and a confused operator. Lock crossovers in service mode (D15) for installer use only. | Crossover values are install-time settings, not operator settings. |
| A16 | **Voice control** ("Hey Temple, start sensitive seniors session") | Modern interaction model | Microphone in a quiet room of meditating people = privacy + spurious-trigger nightmare. The room is silent on purpose. | Touch only. |
| A17 | **Per-session intensity ramp animations the operator must "dance" with the music** (timeline scrubber, draw-in volume curves) | Feels powerful | Programs the operator into being a video editor, not a facilitator. Defeats the "ride the room" model. | D9 arc preset + master fader override. |
| A18 | **Notification banners / system alerts during a session** (macOS update available, Calendar reminder) | macOS does this by default | Will absolutely fire during a session and break the magic. Must be suppressed at the OS level (Do Not Disturb on, automatic updates off, no Calendar account on the kiosk user). | Kiosk user account is locked-down — see Reliability section. |

---

## Audience Profile Model — How "Sensitive vs. Standard vs. Intense" Should Work

This is the single most important interaction model in the product, so it gets dedicated treatment.

### What it controls

A profile is a per-zone *gain ceiling and curve*, not a master scaler:

| Profile | Feet (sub) | Root (bass) | Belly (low-mid) | Heart (mid-high) | Head (high) | Use Case |
|---------|-----------|-------------|-----------------|-------------------|-------------|----------|
| **Sensitive** | -8 dB | -6 dB | -4 dB | -3 dB | -3 dB | Older adults, first-time guests, post-yoga wind-down. Bias *toward* the upper zones; deemphasize the visceral feet/root. |
| **Standard** | 0 dB | 0 dB | 0 dB | 0 dB | 0 dB | Default. Balanced full-range haptic. The reference mix. |
| **Intense** | +3 dB | +3 dB | +1 dB | 0 dB | -1 dB | Friday-night audiences, energetic music, returning enthusiasts who want the full thing. Bias *toward* the visceral. |

### What it does not do

- It does **not** scale the master fader — the operator owns that.
- It does **not** lock the operator out of any zone — the operator can still push any fader up; it just hits the limiter sooner.
- It does **not** change the band-crossover frequencies — those are install-time constants.
- It does **not** auto-select itself based on time of day or "audience detection" — the operator picks per-session, deliberately.

### How it surfaces in the UI

- Profile picker is the **first** thing in the session-setup flow. Big, three-button, body-language descriptions ("Sensitive — for first-time and older guests. Soft contact." / "Standard — balanced." / "Intense — full-body. For energetic rooms.").
- After setup, profile name shows in the title bar and the per-zone meters render their *ceiling line* at the profile's effective max (this is D11 above).
- Profile can be changed mid-session via service-mode-style confirmation, but the default UI does not invite mid-session changes — switching profiles mid-session is a "this room is not what I expected" recovery move, not a normal action.

### Why three profiles, not a continuous knob

Continuous "intensity" knob = decision fatigue + every operator choosing slightly differently + meaningless presets. Three named profiles map to the actual operational decision the operator is making (who is in the room tonight) and produce repeatable, comparable sessions.

---

## Session Arc Model — Time-Based Intensity Curves

Sound-bath facilitator practice is consistent: every session has a build → peak → release shape. We give the operator the option of *automating* the master-fader curve so they can focus on the room.

### The arc preset

A session arc is a master-level envelope over time, with five typed segments:

| Segment | Default | Operator can override |
|---------|---------|------------------------|
| **Settle** (0:00–2:00) | Master ramps from 0 → 50% over 2 min. Bed warms in gently. | Yes, via master fader override at any moment |
| **Build** (2:00–10:00) | Slow ramp from 50% → 75% | Yes |
| **Peak** (10:00–25:00) | Hold near 90% with small breathing variation (±5%) | Yes |
| **Release** (25:00–35:00) | Smooth descent to 35% | Yes |
| **Integration / Silence** (35:00–end) | Hold at 25% or fade to 0%, configurable. Sound-bath facilitator literature is unanimous: the silence is part of the experience. | Yes |

### Three default arc presets (matching the audience profiles)

- **Sensitive Arc — 30 min:** Long settle (4 min), low peak (75%), long integration (5 min)
- **Standard Arc — 45 min:** Balanced
- **Intense Arc — 50 min:** Short settle (1 min), high peak (95%), shorter integration (2 min)

### How the operator interacts with the arc

- The arc visualizes as a thin horizontal timeline at the bottom of the operator UI showing the master curve and current position.
- The master fader is **always live** — touching it overrides the arc at the current point and *re-anchors* the rest of the curve to the operator's level (relative offset preserved).
- A small "back to arc" button restores the automated curve from the current position.
- If the operator never touches the master, the arc runs by itself.

### Why this is a differentiator, not table stakes

A good operator can run sessions without the arc — that's why it's D9, not table stakes. But the arc lets a *less experienced* operator deliver a competent session, lifts the floor of the product, and is repeatable across staff and weeks.

---

## "What If The Song Doesn't Translate?" — The Override Story

This is the founder's specific worry. Here is the layered response, from cheapest to most expensive intervention, that the operator can take during a session:

| # | Intervention | When | Cost to operator |
|---|--------------|------|------------------|
| 1 | **Trust the band split** | Most songs | Zero |
| 2 | **Push one zone fader** (e.g., Belly is thin → push Belly to +3) | When one zone feels wrong | Trivial — one finger move |
| 3 | **Mute one zone** | When one zone is fighting the song (e.g., a sub-heavy track buries the feet — mute feet for that track) | One tap |
| 4 | **Switch audience profile mid-session** (Standard → Sensitive) | When the *whole room* feels too intense | One tap, with a "are you sure" gesture so it doesn't fire by accident |
| 5 | **Skip the song from the source app** | When a song genuinely doesn't translate | Operator's existing skill (alt-tab to Spotify, next track) |
| 6 | **Save current per-zone trim onto a named "song override"** for next time this song plays | When the operator wants the fix to persist | Long-press the song-name display → "remember this balance" |

Critically, this layered model means **we never need to expose EQ to the operator**. Mutes and faders + profile switching + source-skip cover the entire override surface. This is the architecture that lets us reject A1 (per-zone EQ) honestly.

---

## Safety Story — Hearing & Vibration

Vibroacoustic and bass-shaker installations have real safety surface. The web research is consistent on three points; we encode them as features.

### The exposure picture for SoundTemple

- **Hearing.** OSHA threshold for hearing-conservation programs is 85 dBA over an 8-hour day. A 30-45 min session at 90 dBA SPL is well within the safe envelope, *provided we never spike above ~100 dBA*. Bass shakers are quieter acoustically than they feel — they couple energy into the bed, not the air. But at high gain with a bright track, the bed itself can radiate audibly via the wood structure. Limiter must protect against this.
- **Vibration.** Whole-body vibration research suggests 20–50 Hz at moderate amplitudes (<5 mm) is therapeutic; >100 Hz at high amplitude carries risk to vascular and peripheral nervous tissue. Our feet zone runs ~20–90 Hz, well within the therapeutic range. Risk vector is *amplitude*, not frequency — i.e., the limiter is the safety device.
- **Contraindications.** Vibroacoustic safety literature is unanimous on six conditions: pacemakers/defibrillators, first-trimester pregnancy, recent heart attack/severe arrhythmia, active DVT or thrombosis risk, epilepsy, and gallstones/kidney stones.

### Features required by the safety picture

| # | Feature | Required because |
|---|---------|-------------------|
| S1 | **Brick-wall peak limiter per channel before the amplifier** (target: -3 dBFS true-peak ceiling at the audio interface output) | Prevents accidental clipping → speaker/transducer damage AND prevents above-90-dBA harshness. Also covered as T13 above. |
| S2 | **Per-channel RMS limiter** with profile-tied ceiling (Sensitive ≤ -12 dBFS RMS, Standard ≤ -9, Intense ≤ -6) | Protects against sustained-loud passages (the cumulative-exposure case) without preventing brief musical peaks. |
| S3 | **Visible ceiling line on the meter**, labelled with the audience profile | Operator-facing safety affordance. Makes the safety story legible, not hidden. (D11) |
| S4 | **Single-touch fade-to-silence** ("panic stop") | Recovery move for guest distress, hardware fault, sudden harshness. (T16) |
| S5 | **Pre-session contraindications card on the operator UI** — a checklist the operator confirms with the room before starting ("Anyone with a pacemaker? Anyone in their first trimester? Anyone with epilepsy?") | Standardizes the safety announcement. Also produces a tiny audit trail in the log (D16). The operator taps "confirmed" before the session can start. |
| S6 | **Posted contraindications signage at the entry to the bed** (physical product, not software) | Industry standard for vibroacoustic installations. Outside the v1 software scope but goes in the install kit. |
| S7 | **Maximum-loudness governor on Standard/Sensitive profiles** that cannot be exceeded without entering service mode | The operator should not be one accidental fader-shove away from a safety event. Service mode (D15) gates the ability to push past Sensitive/Standard ceilings. |
| S8 | **Auto-fade-out at session end** (no abrupt stops) | Aesthetic + safety. A bed that hard-cuts is jarring and can produce a startle response in deeply relaxed guests. (D12) |

### Disclaimer surface

We are not making medical claims. The product is a *somatic experience*, not therapy. Contraindications messaging mirrors the language of inHarmony / Vibroacoustic Solutions / Zenthesia — "consult your healthcare provider; not for X populations." This goes in operator-facing on-screen text and physical signage at the bed.

---

## Reliability / Kiosk Behavior — What "permanent install" actually requires

| # | Feature | Detail |
|---|---------|--------|
| R1 | **Boot to operator UI in <30 s after power-on**, no human intervention | macOS auto-login → app launched as a LaunchAgent → app enters full-screen kiosk mode. (T17) |
| R2 | **No menu bar, no Dock, no notification banners**, no Mission Control gesture leakage | NSWindow `presentationOptions: .hideMenuBar | .hideDock | .disableProcessSwitching | .disableForceQuit` |
| R3 | **macOS user account dedicated to the kiosk** with no Apple ID, no iCloud, no Calendar account, no Spotlight indexing of guest folders | Removes all sources of background noise (notifications, indexing, sync) |
| R4 | **System-level Do Not Disturb permanent on**, automatic OS updates disabled | Removes update banners and reboot prompts |
| R5 | **Audio-engine watchdog** — if the audio graph dies (rare but real), the app restarts the engine within ~1 s and logs the event | Survives transient Core Audio HAL failures without a full app restart |
| R6 | **App watchdog** — if the app itself crashes, LaunchAgent restarts it within ~3 s | Survives the catastrophic case |
| R7 | **Automatic reconnect to the audio interface** if the USB cable is bumped | Standard pro-audio interface behavior, but our app must handle the device-disappeared / device-reappeared notifications gracefully and restore the channel map |
| R8 | **Service mode hidden behind PIN gesture** (D15) — gives install staff access to calibration, audio interface re-routing, and quit-app | Locks operators out of the things they can break |
| R9 | **Logs to disk with rolling retention** (D16) | Diagnose post-hoc problems without remote access |
| R10 | **No telemetry, no auto-update of the SoundTemple app itself** — versioning is manual via service mode | PROJECT.md privacy constraint; also "auto-update broke the install at 3 AM" is an unacceptable failure mode |

---

## Visual Companion — Scope for v1

The visual companion screen (D1) deserves a brief feature carve-out so it doesn't grow into a v1 timesink.

| Scope for v1 | Out of v1 scope |
|--------------|-----------------|
| One scene: an octagonal, body-down luminance gradient mirroring the bed itself, where each ring pulses in brightness driven by that zone's RMS over OSC | Multiple scene library |
| Pulses driven by OSC messages from the audio engine (one OSC bundle per ~16 ms) | Beat detection / tempo-synced visuals |
| Quiet, slow, long-decay aesthetic (no flashing, no strobe — guests are eyes-closed but staff and door are eyes-open) | Reactive fast visuals |
| Display fills its monitor, no chrome | Window management, multi-monitor layouts |
| Survives the audio app crashing (visualizer keeps showing a calm baseline if OSC stops) | Visualizer-app crash recovery into the audio app — they are independent |

The visual companion is best built as a **separate small process** (Three.js in a chromeless web view, or a tiny SwiftUI MetalKit app) that subscribes to OSC. This keeps it from blocking the audio thread and lets the visualizer be replaced/upgraded without touching the audio engine.

---

## Feature Dependencies

```
T1 (system audio capture)
   └──required by──> T3 (band routing)
                        └──required by──> T2 (5-channel output)
                                              └──required by──> T4, T5, T6 (master/per-zone/mute)
                                                                   └──required by──> T7 (meters)
                                                                                        └──required by──> T13 (limiter visible against meter ceiling)

T9 (audience profile)
   └──configures──> T13 (limiter) ceilings
   └──configures──> S2 (RMS limiter) ceilings
   └──configures──> D11 (visible ceiling line)
   └──referenced by──> D9 (session arc) defaults

T10 (preset save/recall)
   └──depends on──> T9 (profile is part of preset)
   └──depends on──> T5 (zone trims are part of preset)
   └──depends on──> D9 (arc is part of preset, when applicable)

T11 (channel calibration mode)
   └──required by──> T2 (you cannot trust 5-channel routing without verifying it)
   └──used by──> D14 (install-team channel-test)

T14 (boot-to-app kiosk) + T17 (recoverable from power) + R1–R10 are a single tightly coupled cluster
   └──depends on nothing else; everything else depends on this being right

D1 (visual companion)
   └──depends on──> audio engine emitting per-zone RMS over OSC
   └──independent process — does NOT block audio thread

D9 (session arc)
   └──drives──> T4 (master fader)
   └──overrideable by──> T4 (operator touching master breaks the arc, with re-anchor)

D7 (now-playing surfacing) is independent; nice-to-have, not load-bearing
```

### Dependency Notes

- **Calibration (T11) before everything:** The product cannot ship to The School without verified wiring. This is the install gate.
- **Audience profile (T9) precedes preset model (T10):** A preset needs to know which profile it was saved under. Build T9 first, then T10.
- **Limiter (T13/S1/S2) and audience profile (T9) are co-designed:** The limiter ceiling is *defined by* the profile. They cannot be built independently.
- **Session arc (D9) sits on top of master (T4):** Build T4 first; D9 layers an envelope on top.
- **Visual companion (D1) is the last dependency-free feature:** Can be built in parallel with anything that emits per-zone RMS — does not block audio engine work.
- **Service mode (D15) gates several install/recovery features (T11, T12, D14):** Build the gate first, then put dangerous things behind it.

---

## MVP Definition

### Launch With (v1) — what The School needs the night the doors open

The minimal set that lets a trained venue staffer run a great session for paying guests:

- [ ] **T1** System audio capture (Spotify / file) — *non-negotiable, the Core Value*
- [ ] **T2** 5-channel mono output to the audio interface
- [ ] **T3** Frequency-band routing
- [ ] **T4 / T5 / T6** Master fader, per-zone fader, per-zone mute
- [ ] **T7** Per-zone level meters
- [ ] **T8** Play / pause transport (mutes the bed; source plays/pauses in source app)
- [ ] **T9** Audience profile picker (Sensitive / Standard / Intense)
- [ ] **T10** Save / recall named session presets
- [ ] **T11** Channel calibration mode
- [ ] **T12** Per-channel install-time gain trim
- [ ] **T13 / S1 / S2** Per-channel peak + RMS limiter, profile-tied
- [ ] **T14 / R1–R10** Kiosk behavior + reliability
- [ ] **T15** Session timer
- [ ] **T16 / S4** Single-touch fade-to-silence
- [ ] **T17** Recoverable from power cycle
- [ ] **T18** No-internet operation
- [ ] **D2** One-screen operator UI
- [ ] **D3** Spectral-distribution display (live FFT of captured stream → zone bars)
- [ ] **D4** Body-zone labels everywhere
- [ ] **D11** Visible ceiling line on meters
- [ ] **D12** Fade-in / fade-out on session start/end
- [ ] **D15** Service mode behind gesture
- [ ] **D16** Logs to disk
- [ ] **S5** Pre-session contraindications confirmation card

### Add After v1 ships and is running (v1.x — first month or two of real use)

- [ ] **D1** Visual companion display — *defer until audio engine is rock-solid*; stub OSC emission earlier so the visualizer can be developed in parallel
- [ ] **D5** Pre-show audition mode
- [ ] **D7** Now-playing metadata surfacing
- [ ] **D8** Silence detection / haptic noise gate
- [ ] **D9** Session arc presets (build / peak / release automation)
- [ ] **D13** Persistent session-active status
- [ ] **D14** Install-team channel-test sequence
- [ ] **S7** Service-gated max-loudness governor

### Future Consideration (v2+) — only if real use validates the need

- [ ] **iPad operator remote** (over OSC) — once the operator is asking for it, not before
- [ ] **Per-song zone-balance memory** (D6 with persistence keyed on track ID)
- [ ] **Stem separation** (background pre-process for repeat songs, real-time crossfade)
- [ ] **Visualizer scene library** (more than one scene)
- [ ] **Multi-venue / cloud preset sync** — only if SoundTemple becomes a multi-installation product

### Deliberately Never

The Anti-Features table is the canonical list. Every "should we add X?" check goes against it first.

---

## Feature Prioritization Matrix

| Feature | User Value | Implementation Cost | Priority | Notes |
|---------|------------|---------------------|----------|-------|
| T1 System audio capture | HIGH | HIGH (ScreenCaptureKit edge cases) | P0 | The Core Value sentence; cannot ship without it |
| T2 5-channel output | HIGH | MEDIUM (Core Audio HAL channel-map work) | P0 | The hardware needs it |
| T3 Frequency-band routing | HIGH | MEDIUM (vDSP biquad design) | P0 | The magic |
| T4–T6 Master / fader / mute | HIGH | LOW | P0 | One day of work each |
| T7 Meters | HIGH | LOW (Combine throttle to UI) | P0 | Required for live ops |
| T9 Audience profiles | HIGH | LOW–MEDIUM (config + limiter ties) | P0 | The single feature that makes the product flexible |
| T10 Preset save/recall | HIGH | MEDIUM (SwiftData persistence) | P0 | Without this, every session is a redial |
| T11 Calibration mode | HIGH | LOW–MEDIUM (channel-cycle UI + pink noise file) | P0 | Install gate |
| T13/S1/S2 Limiter | CRITICAL | MEDIUM (per-channel RMS + true-peak detector) | P0 | Safety, non-negotiable |
| T14 + R1–R10 Kiosk | HIGH | MEDIUM (LaunchAgent, NSWindow opts, watchdog) | P0 | Required for unattended op |
| T16/S4 Fade-to-silence | HIGH | LOW | P0 | Safety + composure recovery |
| S5 Contraindications card | HIGH | LOW | P0 | Safety surface |
| D2 One-screen UI | HIGH | MEDIUM (UI craft) | P0 | The aesthetic decision |
| D3 Spectral display | HIGH | MEDIUM (FFT + zone-bar render) | P0 | Operator's situational awareness |
| D4 Body-zone labels | HIGH | LOW | P0 | Trivial; massive operator clarity win |
| D11 Visible ceiling line | MEDIUM | LOW (already drawing meter) | P1 | Makes safety legible |
| D12 Fade in/out | MEDIUM | LOW | P1 | Aesthetic polish |
| D15 Service mode | HIGH | LOW–MEDIUM (PIN flow + gated screens) | P1 | Required to lock operators out of breaking it |
| D16 Logs | HIGH | LOW (swift-log + rolling files) | P1 | Required for post-hoc diagnosis |
| D1 Visual companion | MEDIUM | HIGH (separate app, OSC bridge, scene craft) | P2 | Big experiential lift; not required for first session |
| D5 Audition mode | MEDIUM | LOW | P2 | Quality-of-life for ops |
| D7 Now-playing | LOW–MEDIUM | LOW (MediaRemote private framework — verify) | P2 | Nice-to-have |
| D8 Silence detection | MEDIUM | LOW | P2 | Polish |
| D9 Session arc | MEDIUM | MEDIUM (envelope engine + UI timeline) | P2 | Lifts the floor for new operators |
| D13 Active status | LOW | LOW | P2 | Front-of-house glance |
| D14 Channel test seq | MEDIUM | LOW (extension of T11) | P2 | Install/maintenance |
| Stem separation | MEDIUM | HIGH | P3 (v2) | Defer until band routing is validated insufficient |
| iPad remote | LOW | HIGH | P3 (v2) | Defer until operator asks |
| Visualizer scene library | LOW | HIGH | P3 (v2) | Defer until first scene validated |

**Priority key:**
- **P0:** Required for v1 launch. Without it, the operator cannot run a session safely or successfully.
- **P1:** Should ship in v1; can slip a week if needed but not into v1.x.
- **P2:** v1.x — within the first month or two after launch, prioritized by what real use surfaces.
- **P3:** v2+ — only if validated by actual operator use.

---

## Competitor Feature Analysis

| Feature | inHarmony Cushion / Practitioner | Zenthesia Bed | Subpac/Woojer wearable | Sound-bath facilitator (in person) | Spa multi-zone audio | **SoundTemple** |
|---------|----------------------------------|----------------|--------------------------|--------------------------------------|----------------------|-----------------|
| **Audio source** | App library (curated) | Curated content | Any audio (line-in / Bluetooth) | Acoustic instruments | Sources fed via mixer | **Any system audio (Spotify/YouTube/Apple Music/file)** |
| **Channels / zones** | 1 cushion (1 zone) or 2-zone lounge | Single bed, 2 main + 8 satellite transducers | 1 wearable (single point) | N/A — guests immerse themselves in the room | Multi-room, single-channel per room | **5 body zones across an 8-person bed** |
| **Group experience** | Single user | Single user (multi-bed = multi-cost, no shared signal) | Single user | Yes, group; facilitator-led, no tech | Multi-room, separate audience per room | **Yes — 8 people, shared central feet pulse, single shared signal** |
| **Operator model** | None — user-driven app | Practitioner-led on a single bed | None — user-driven | Facilitator owns everything | Receptionist / staff toggles preset | **Trained venue staff with operator UI** |
| **Profile / intensity** | Volume only | Volume + content selection | Volume only | Facilitator improvises | Volume only | **Per-zone gain ceiling tied to audience profile** |
| **Session structure** | App tracks | App tracks | None | Build / peak / release (manual) | None | **Optional automated arc, operator-overrideable** |
| **Safety** | FDA Class I, contraindications listed | Contraindications listed | Volume warning | Facilitator's responsibility | Sound-masking limit | **Per-channel limiter, profile-gated ceilings, contraindications card** |
| **Visual companion** | App animations | None | None | Candles / dim lighting | None | **Dedicated screen, OSC-driven ambient scene** |
| **Calibration story** | None (consumer) | Install guide | None | None | Installer-only | **In-app channel test + per-channel trim in service mode** |
| **Lock-down / kiosk** | N/A | N/A | N/A | N/A | Yamaha ProVisionaire Touch Kiosk-style lock-down | **Kiosk mode + service-PIN gate** |
| **Cloud / accounts** | App account, content library | Local | App account | None | Local | **None (single venue, all local)** |

**The unoccupied space SoundTemple owns:** *group, shared, system-audio, operator-mediated.* Every other category here is single-user, library-locked, or operator-less. The combination of all four is novel.

---

## Rams Principles — Where the Product Most Expresses Them

For each of the 10 Rams principles, the feature(s) that most express it:

| Principle | Where it shows up |
|-----------|-------------------|
| **Innovative** | T3 frequency-band routing (the magic), T9 profile-as-ceiling (not master-scale) |
| **Useful** | T4–T7 master + faders + meters + mute (the toolkit, no more) |
| **Aesthetic** | D1 visual companion, D12 fades, the prototype's Apple HIG dark glass language |
| **Understandable** | D4 body-zone labels (Hz is secondary), D3 spectral display, D11 ceiling line |
| **Unobtrusive** | T14 boot-to-app kiosk (no chrome), D15 service mode hidden, R3 stripped macOS user account |
| **Honest** | T11 calibration (verify, don't claim), T13/S1/S2 limiter (protect, don't pretend), D16 logs (admit when it failed), the entire anti-features list (don't add what we know we shouldn't) |
| **Long-lasting** | T12 install-time trim (set once), R10 no auto-update, D14 install-team test (maintenance discipline) |
| **Thorough down to the last detail** | The operator's hand can land on any part of the UI and find a single, precise affordance — no overflow menus, no settings drawers |
| **Environmentally friendly** | Single Mac mini (low power), no cloud, no perpetual-streaming server, hardware that lasts a decade |
| **As little design as possible** | D2 one-screen UI; the entire anti-features table; the choice of 3 audience profiles (not a knob); the choice not to expose EQ |

---

## Sources

### Vibroacoustic / wellness products
- [10 Top Vibroacoustic Therapy Devices & Beds 2026: Full Review & Comparison — outliyr.com](https://outliyr.com/best-vibroacoustic-therapy-devices)
- [Zenthesia High-Fidelity Vibroacoustic Sound Therapy Beds](https://zenthesia.com/)
- [Vibroacoustic Solutions — Modular VAT Bed Systems](https://vibroacousticsolutions.com/collections/vibroacoustic)
- [inHarmony Interactive — Vibroacoustic Cushions and App](https://iaminharmony.com/)
- [inHarmony Music Meditations App](https://iaminharmony.com/pages/inharmony-music-meditations-app)
- [Apollo Neuro — touch-therapy device with named intensity presets](https://apolloneuro.com/)
- [Apollo vs Sensate comparison — preset modes and intensity model](https://www.juliebjelland.com/hsp-blog/exploring-stress-management-devices-apollo-vs-sensate)
- [Pulsetto / Sensate / Apollo Neuro vagus nerve devices comparison](https://www.drcarrierigoni.com.au/blog/a-comparative-review-of-the-pulsetto-sensate-and-apollo-neuro-vagus-nerve-devices)

### Wearable haptics
- [Woojer Vest 3](https://www.woojer.com/products/vest-3)
- [Subpac vs Woojer comparison — Soundboxlab](https://www.soundboxlab.com/hometheaters/subwoofer/subpac-vs-woojer/)
- [Woojer review — TechRadar](https://www.techradar.com/reviews/gaming/gaming-accessories/woojer-review-1286704/review)
- [Tactile transducer overview — Wikipedia](https://en.wikipedia.org/wiki/Tactile_transducer)

### Sound-bath facilitation
- [How To Create a Sound Bath — Ohm Store](https://www.theohmstore.co/blogs/our-stories/how-to-create-a-sound-bath-a-guide-to-facilitating-for-friends-and-clients)
- [Playing the Crystal Singing Bowls — Designing and Leading a Sound Bath (Yoga Sound Bath)](https://www.yogasoundbath.com/blog/playing-the-crystal-singing-bowls-a-complete-guide-to-designing-and-leading-a-sound-bath)
- [Sound Bath Facilitation Skills — Sound Magic Ireland](https://www.soundmagicireland.com/post/what-makes-a-great-sound-bath-facilitator-a-personal-reflection)
- [Sound Baths: The Complete Guide 2026 — Shanti Bowl](https://www.shantibowl.com/blogs/blog/guide-to-sound-baths-and-sound-bathing-therapy)
- [How the Body Integrates Sound After the Session Ends — Aurras](https://aurras.com/how-the-body-integrates-sound-after-the-session-ends)

### Operator / kiosk control systems
- [Yamaha ProVisionaire Touch Kiosk — operator lock-down model](https://usa.yamaha.com/products/proaudio/software/provisionaire/index.html)
- [ProVisionaire feature overview — AVIXA](https://xchange.avixa.org/posts/discover-provisionaire-total-control-from-design-to-operation)
- [Spa sound systems — multi-room control + memory functions](https://electronicsadvisor.org/best-sound-system-for-spa/)
- [Health and wellness center sound systems](https://www.proacousticsusa.com/health-and-wellness-center-sound-system-for-lobby-and-private-rooms-with-18-yamaha-in-ceiling-loudspeakers.html)
- [AV system design best practices for venues — 21st Century AV](https://21stcenturyav.com/av-system-design-for-large-venues/)

### DJ controllers (live-ride model)
- [DJ controller EQ and filters — DJ TechTools](https://djtechtools.com/2011/12/07/filter-vs-eq-which-when-why/)
- [Adding EQ, filters, and effects — Digital DJ Tips](https://www.digitaldjtips.com/rock-the-dancefloor/adding-eq-filters-and-effects/)
- [The right DJ controller — Reloop](https://www.reloop.com/the-right-dj-controller)

### Safety — hearing & vibration
- [OSHA Occupational Noise Exposure overview](https://www.osha.gov/noise)
- [OSHA Technical Manual Section III Chapter 5 — noise & vibration](https://www.osha.gov/otm/section-3-health-hazards/chapter-5)
- [Whole-body vibration — Wikipedia](https://en.wikipedia.org/wiki/Whole-body_vibration)
- [Frequency-dependent effects of vibration on physiological systems — PMC](https://pmc.ncbi.nlm.nih.gov/articles/PMC4694567/)
- [Safety and severity of accelerations from WBV devices — PMC](https://pmc.ncbi.nlm.nih.gov/articles/PMC3688642/)
- [Vibroacoustic therapy contraindications — The Great Awakening](https://great-awakening.org/cautions-to-vibroacoustic-therapy-guidelines/)
- [Vibrosound — Safety information](https://vibrosound.com.au/en-us/pages/safety-information)
- [Sound healing contraindications — Sensoryland](https://www.sensoryland.com/blog1/sound-healing-contraindications)
- [Whole body vibration side effects & contraindications — MelioGuide](https://melioguide.com/osteoporosis-treatment/whole-body-vibration-therapy-contraindications/)

### Calibration / installation practice
- [Pink noise calibration — Sound on Sound](https://www.soundonsound.com/techniques/mixing-pink-noise-reference)
- [Blue Sky Calibration Test Files — bandwidth-limited pink noise](https://abluesky.com/support/blue-sky-calibration-test-files/)
- [Audio testing and calibration — pink noise](https://www.audiopinknoise.com/audio-testing-and-calibration/)

### Design language
- [Dieter Rams — Ten Principles of Good Design (IxDF)](https://ixdf.org/literature/article/dieter-rams-10-timeless-commandments-for-good-design)
- [Dieter Rams Design and His 10 Principles — Line and Dot Studio](https://lineanddotstudio.com/blog/dieter-rams-design-and-his-10-principles-simplicity-that-shaped-modern-living/)
- [Dieter Rams and Radios — Erwitt Radio](https://erwittradio.com/en-int/blogs/approfondimenti/dieter-rams-il-design-nel-mondo-audio)
- [Braun's 10 principles of good design](https://www.braun-audio.com/en-CH/10principles)

---
*Feature research for: Permanent 5-channel haptic sound-bed installation*
*Researched: 2026-04-25*
