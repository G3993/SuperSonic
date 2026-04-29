# SoundTemple — UX Punchlist (v4 → Apple-grade)

**Source of truth screenshot:** `screenshots/soundtemple-v4.png`
**Reference design:** `prototype-v1.html`
**Implementation under review:** `SoundTemple/UI/ContentView.swift`

The current build draws the octagon and the channel rail, but the screen reads as a **static diagram of a thing**, not a **live instrument transforming sound**. The user cannot see audio entering, cannot see audio being split, cannot see audio leaving. Until that triad is visible, no amount of polish will make it feel Apple-grade. The P0 list below is ruthlessly focused on that.

---

## P0 — Blocks "feels Apple" (5 items, do these first)

### P0-1 — There is no visible audio source. The empty state hides the entire purpose.
- **What's wrong:** The screenshot shows the octagon at full brightness with zero signal flowing. There is no waveform, no spectrum, no level — yet the rings are rendered at 100% opacity, which trains the eye to ignore them as decoration. The "No source / Select output…" pills in the top bar are the only clue that the app is idle, and they look like form chrome rather than a primary action.
- **Why it matters:** **Aesthetic-Usability Effect inverted** — a beautiful UI that does nothing on launch reads as broken, not minimal. Users decide in <1s whether the app "works."
- **Concrete fix:** When `sourceLabel == "No source"`, dim all rings to ~20% and overlay a single, large, centered affordance: **"Listen"** button (capsule, system materials, glowing 1pt accent ring, ~180×52pt) that opens the source menu. Subtitle underneath in `labelTertiary`: "Capture system audio, open a file, or play a test tone." Remove the source pill from the top bar in this state — Hick's Law: one decision, not three.

### P0-2 — Source audio is invisible. No incoming waveform.
- **What's wrong:** The user pipes Spotify into the app and sees… the same octagon. There is no representation of "the music you just played is now inside this app." The bridge between *their* audio and *this* visual is missing entirely.
- **Why it matters:** **Jakob's Law** — every audio app the user has ever touched (QuickTime, Logic, Audacity, even Spotify itself) shows a waveform or spectrum of the playing source. Its absence violates an established mental model.
- **Concrete fix:** Add a thin (~64pt tall) **live source strip** docked to the top of the stage area, immediately under the topbar. Single horizontal scrolling waveform OR a compact full-spectrum analyzer (256-band, log-frequency x-axis). Pure white on black, ~30% opacity at rest, full opacity on signal. This is the "in" of the in→transform→out story.

### P0-3 — The split is not visible. There are no band dividers on the spectrum.
- **What's wrong:** The five zones are labeled by *body part*, not by *frequency*. A first-time user sees "Head / Heart / Belly / Root / Feet" and has no idea that Head = 2.5–12 kHz and Feet = 20–90 Hz. The crossover that *is* the product is hidden in code (`RING_BANDS` in the prototype) and never surfaced visually.
- **Why it matters:** **Law of Common Region + Miller's Law** — five bands is exactly at the edge of working memory; chunking them visually is the difference between "comprehensible" and "overwhelming." Right now the link between zone color and frequency band is invisible.
- **Concrete fix:** On the source spectrum strip from P0-2, draw 4 vertical hairline dividers at 90 / 220 / 700 / 2500 Hz using each zone's grayscale color. Tint each band region with a 6% wash of its zone color. Above each band, set a tiny `labelTertiary` label: "Feet · 20-90 Hz", "Root · 90-220 Hz", etc. Now the user *sees* the split happen.

### P0-4 — No "energy travels from spectrum to ring" animation. The transformation is silent.
- **What's wrong:** Even with a working spectrum and lit-up rings, there is nothing connecting them. The eye must infer that "the bass blob in the spectrum" caused "the Feet ring to glow." That cognitive leap is the magic moment, and you're making the user do it themselves.
- **Why it matters:** **Doherty Threshold + Aesthetic-Usability Effect** — sub-400ms causal feedback is what makes interfaces feel "alive." This is the single highest-leverage animation in the entire app.
- **Concrete fix:** When a band's level crosses a threshold, emit a soft particle/ribbon (Canvas, ~150ms, ease-out) from the band's centroid on the source strip down toward the matching ring on the octagon. Don't make it literal arrows — a faint vertical streak of the zone's color, blurred, additive blend. Five concurrent streams = the music being "decomposed in real time." This is the screenshot you put on the marketing page.

### P0-5 — Rings at 100% opacity all the time = no signal hierarchy.
- **What's wrong:** In the screenshot, with no audio playing, every ring band and every transducer dot is at full brightness. So when audio *does* play, the lift from `pulse > 0.04` (a `+drop-shadow`) is barely perceptible against an already-fully-painted shape. You've used your dynamic range before the music starts.
- **Why it matters:** **Von Restorff** — a thing only feels alive if its baseline is quiet. The pulse needs somewhere to rise from.
- **Concrete fix:** Drop the resting opacity of every ring band to ~28% and every transducer dot to ~35%. Drive opacity (not just glow) from the smoothed level: `opacity = 0.28 + 0.72 * smoothedRMS`. The bed should look like a sleeping speaker until music starts, then breathe up to full presence. Ripples and glow then read as *additional* energy, not the only signal.

---

## P1 — Polish (the difference between "good" and "ships")

### P1-6 — Channel rail is overloaded; redundant with the octagon.
- **What's wrong:** Five identical strips with fader + meter + vol readout + trim readout + M + ø + Play. That's 7 controls × 5 zones = 35 affordances visible at idle. The octagon already shows level and is already clickable.
- **Why it matters:** **Hick's Law + Tesler's Law** — you're not reducing complexity, you're displaying it. The pro DAW look-and-feel fights the "Sonos for the body" positioning.
- **Concrete fix:** Collapse each strip to: zone name, single horizontal meter (not vertical), one fader. Move M / ø / Play / trim into a hover-revealed disclosure or a per-zone "info" sheet. The screenshot should show 5 calm rows, not a Pro Tools mixer.

### P1-7 — "Play" buttons on every channel strip create a phantom feature.
- **What's wrong:** "Play" on a per-channel strip implies "this channel plays a sample." It actually nudges the gain. That's two kinds of "play" colliding.
- **Why it matters:** **Jakob's Law** — "Play" universally means "start media." Mislabeling it costs trust the first time a user clicks it expecting Spotify to start.
- **Concrete fix:** Rename to **"Test"** (or use an SF Symbol `speaker.wave.2.bubble`). Better: remove from the rail entirely; "test fire a zone" lives on the octagon (click the ring) and the keyboard 1–5 shortcut already exists.

### P1-8 — Ring labels (HEAD/HEART/BELLY/ROOT/FEET) missing from the octagon.
- **What's wrong:** The prototype renders bold uppercase ring labels inside each band. The Swift Canvas does not. Without them the octagon is an abstract stack of grays.
- **Why it matters:** **Law of Proximity** — the label belongs *on* the band, not 480pt away in the channel rail. Shipping the channel name once, on the thing itself, is more honest.
- **Concrete fix:** Add `ctx.draw(Text(...))` calls inside `OctagonView.body` at the apothem-midpoint of each band's top edge. SF Pro 11pt, +0.12em tracking, uppercase, `labelPrimary` on dark bands and `Color(white: 0.10)` on light bands (auto-pick by band luminance).

### P1-9 — Master fader has no visible reference; the "100" is unitless.
- **What's wrong:** Top-bar slider with "100" next to it. 100 of what? Percent? MIDI CC? dB? The screenshot literally shows a value with no unit.
- **Why it matters:** **Tesler's Law** — irreducible complexity should be exposed honestly. A unitless number reads as either lazy or scary, depending on the user.
- **Concrete fix:** Display as either `−12.0 dB` (audio-pro honest) or `74%` (Sonos-friendly). Pick one and commit. Right-align with `monospacedDigit()` in 11pt — you already have that pattern in the channel strips.

### P1-10 — Top-bar source/output pills are visually identical and crowd the brand.
- **What's wrong:** "SoundTemple" + "No source" + "Select output…" + Master + Panic compete for the same horizontal real estate at equal weight. The brand shrinks to noise.
- **Why it matters:** **Von Restorff** — when everything is a pill, nothing reads as primary.
- **Concrete fix:** Brand left, then a single **Source** pill (which is also the empty-state CTA from P0-1). Push Output settings into a `gear` icon menu on the right, next to Master. Panic stays prominent — that's correct.

### P1-11 — Transducer dots are pure decoration when no signal is firing.
- **What's wrong:** 33 dots painted at full opacity contribute visual noise without information. They should be the *finest* layer in the hierarchy.
- **Why it matters:** **Law of Common Region** — high-frequency repeating motifs read as texture, not content. Your signal lives in the bands, not the dots.
- **Concrete fix:** Resting opacity ~22%, ring stroke 0.5pt instead of 1pt. On `pulse > 0.10` for the dot's parent zone, fade the dots in to full opacity *and* add a single ripple ring (Canvas-stroked octagon at radius+8pt, opacity decaying over 220ms). The dots become event indicators, not background.

### P1-12 — Hover tooltip (top-left placement) is far from the cursor.
- **What's wrong:** `tooltip(for:)` is hardcoded to `.padding(.top, Design.topbarHeight + 16); .padding(.leading, 24)` — i.e., always pinned to the top-left, regardless of which ring is hovered. The user's eye has to ping-pong from cursor → corner.
- **Why it matters:** **Fitts's Law + Law of Proximity** — relevant info should appear near its trigger.
- **Concrete fix:** Track the hovered ring's centroid in the canvas coordinate space and place the tooltip ~14pt offset from the cursor (the prototype does this with `mousemove`). Use a `GeometryReader` + a `@State var hoverPoint: CGPoint?` updated from `.onContinuousHover`.

### P1-13 — Selected zone highlight is barely visible.
- **What's wrong:** Selection state on a strip = `Color.white.opacity(0.05)` background and a 1pt thicker color stripe. On an OLED-black UI that's about 2 perceptual units of contrast.
- **Why it matters:** Users need to see "this is the zone I'm controlling" instantly when they reach for the fader.
- **Concrete fix:** Selected strip: 0.5pt stroke around the strip in `Color.white.opacity(0.18)` + lift the zone color stripe from 3pt to 5pt and to full opacity. Selected ring on the octagon: outline the band's outer octagon in 1.5pt `Color.white.opacity(0.35)` (you already do `0.25` for hover; selection should be visibly stronger than hover).

---

## P2 — Nice to have

### P2-14 — No persistent "now playing" line.
- **What's wrong:** Once audio is captured, there's nowhere that says "Capturing: Spotify" or "Playing: track.wav · 2:14".
- **Why it matters:** **Jakob's Law** — every media app has this. Its absence is a small but constant friction.
- **Concrete fix:** Single line of 11pt `labelSecondary` text under the source spectrum strip. Source name + elapsed time only. No artwork, no metadata fetch — keep it honest and offline.

### P2-15 — No transition between empty state and active state.
- **What's wrong:** Toggling a source pops the spectrum/rings to "alive" with no easing.
- **Concrete fix:** 280ms `.easeOut` opacity + 4pt downward translate on the source strip. The bed "wakes up" rather than flickering on. Use the `cubic-bezier(0.32, 0.72, 0, 1)` curve from the prototype (`Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.28)`).

### P2-16 — `1`–`5` keyboard shortcuts toggle mute, but the prototype uses them to *fire* a zone.
- **What's wrong:** Current Swift binds `1`–`5` to `toggleZoneMute(z)`. That's a destructive toggle (one tap mutes, next tap un-mutes), not a momentary trigger.
- **Concrete fix:** Match the prototype: `1`–`5` is a momentary "test fire" — bump zone gain to 1.0 for 180ms then restore. Mute should require a modifier (e.g. `⌥1`–`⌥5`) so it can't be hit by accident during a session.

### P2-17 — Five zone names use mixed sentence case ("Head") but channel labels are all-lowercase ("vol", "trim").
- **What's wrong:** Inconsistent register. Apple HIG uses sentence case ("Volume", "Trim") for primary labels.
- **Concrete fix:** Capitalize secondary labels OR drop them entirely (the meter + fader speak for themselves). Pick one. Don't mix.

### P2-18 — Panic button is destructive but visually loud at all times.
- **What's wrong:** Apple system red capsule, full opacity, top-bar real estate equal to Master. Always shouting.
- **Concrete fix:** Rest state: `Color.white.opacity(0.06)` background, red label only. On hover: full red fill. Same affordance, less constant alarm.

### P2-19 — Window minimum 1100×720 may force the rail to crowd on a 13" laptop during dev.
- **Concrete fix:** Bump rail to a `% width` (e.g. `clamp(380, 30vw, 520)`). Or accept that this is a kiosk app for a Mac mini + touch monitor and leave it; just be intentional.

---

## Priority order (do these in this sequence)

1. **P0-5** (drop resting opacity) — 30 min, immediately makes everything else more visible.
2. **P0-1** (empty-state Listen CTA) — 1–2h, fixes the "is it broken?" first impression.
3. **P0-2 + P0-3** (source spectrum strip with band dividers) — 1 day, this is the headline visualization.
4. **P0-4** (energy ribbons spectrum→ring) — half day, this is the "magic" beat.
5. Then P1 in order of effort/impact ratio.

After P0-1 through P0-5 land, take a fresh screenshot and we iterate again.
