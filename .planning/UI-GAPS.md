# SoundTemple — Prototype vs SwiftUI Gap Report

**Reference:** `prototype-v1.html` (HTML/CSS/JS prototype)
**Implementation:** `SoundTemple/UI/ContentView.swift` + screenshot at `screenshots/soundtemple-screen.png`
**Verdict:** The Swift port has the *macro layout* (top bar / octagon / right rail) but is missing essentially all of the visual identity, materials, and interactivity that make the prototype feel like the prototype. Below: every observable gap.

---

## 1. Octagon stage

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Transducer dots | 32 dots around the 4 outer rings (8 per ring at edge midpoints) + 1 large central dot for Feet | **None.** Bare octagons only. | Add per-zone overlays inside `OctagonView`. Compute edge-midpoint positions: `rMid = ((rOuter+rInner)/2) * cos(π/8)`, then 8 angles at `-π/2 + i·π/4`. Draw via `Canvas` `ctx.fill(Path(ellipseIn: …))` per dot, sized r=11 (and r=22 for the central Feet dot). Make them their own `ZStack` overlay so each dot can be a `Button` for hit-testing. |
| Equal-width rings | 4 outer rings each ~50pt thick (340→290→240→190), plus a thicker dark band 190→110, then a solid white(ish) inner octagon at r=110 | Five rings spaced **evenly** at `[340, 272, 204, 136, 68]` — no thicker dark band, no solid inner disc. The inner radii in your code do not match the prototype's `RADII` table. | Replace `radii` with the prototype's exact table: outer/inner pairs `head 340/290`, `heart 290/240`, `belly 240/190`, `butt 190/110`, and `feet` as a *filled* octagon at radius 110 (no inner cutout). |
| Color ramp | Light → dark grayscale top-down: `#f0f0f0, #b8b8b8, #7a7a7a, #3a3a3a, #0d0d0d` | Roughly correct order but values are off (`0.94, 0.72, 0.48, 0.23, 0.05`) and lifted by RMS-driven brightness | Use the exact hex values from the prototype's `RINGS` array. Keep RMS lift but cap it at +0.15 brightness — current +0.25 oversaturates the light rings. |
| Pulse-on-audio | CSS `--pulse` per band: brightens band, adds drop-shadow glow proportional to level; per-transducer dot gets `scale(1 + pulse*0.7)` and a glow filter | Approximate band brighten + outline stroke glow on band only; transducers don't exist so they can't pulse | Drive each band's color brightness *and* a `.shadow(color: c.opacity(0.5*pulse), radius: 28*pulse)` modifier. For dots, animate `.scaleEffect(1 + pulse*0.7)` with `.shadow`. The MeterStore already exposes `zoneRMS(z)` per frame — feed that to a `@State pulse: [CGFloat]` smoothed at quick attack / slow release (k=0.55 attack, 0.10 release, matching the prototype's lerp). |
| Hover-on-band selection | Hovering a band brightens it and selects the matching channel strip on the right | None — `Canvas` is non-interactive | Replace `Canvas` with a `ZStack` of `Path`-shaped `Button`s (one per band). Use `.onHover { hovering in … }` + `.contentShape(BandShape)` so only the *ring annulus* hit-tests, not the bounding rect. Feed hover state up to a `@State selectedZone` that the right rail reads to highlight its strip. |
| Click on band → trigger ring | `mousedown` triggers ring (animation + sound) | None | `.onTapGesture { appState.triggerRing(z) }` — and add `triggerRing` on AppState which enqueues a `.fireZone(z)` command for the engine. |
| Double-click → mute | Toggles channel mute | None | `.simultaneousGesture(TapGesture(count: 2).onEnded { appState.toggleZoneMute(z) })`. |
| Scroll wheel → volume | Wheel up/down adjusts that ring's volume by ±4 | None | Wrap each band in a `NSViewRepresentable` containing an `NSView` override of `scrollWheel(with:)` — SwiftUI has no native `.onScrollWheel` on macOS. |
| Legend (bottom-left) | 5 swatch + "Head · Channel 1 · 8 transducers" rows in 12px label-3 gray | Missing | Add a `VStack` overlay anchored bottom-leading on the stage with 5 `HStack`s of a 10pt `Circle` swatch + descriptive `Text`. |

---

## 2. Top bar

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Material backdrop | `rgba(20,20,22,0.72)` + `backdrop-filter: saturate(180%) blur(28px)` over an ambient radial wash | Solid `Color.black.opacity(0.95)` on the whole window, no blur | Bridge to AppKit: `struct VisualEffectView: NSViewRepresentable` wrapping `NSVisualEffectView` with `material = .headerView`, `blendingMode = .behindWindow`, `state = .active`. Apply as the `.background()` of the top bar. Set the window background to clear so blur composites. |
| Body backdrop wash | Two soft radial gradients in `body::before` over pure black | Flat black | Add to root `ZStack`: `LinearGradient`/`RadialGradient` of `Color(white:0.5).opacity(0.10)` at top-left and bottom-right over `Color.black`. |
| Brand mark | Glowing white 8pt dot + "Sound Bed" semibold + lighter "Controller" small | Plain "SoundTemple" text only | Add an 8pt `Circle().fill(.white).shadow(color:.white.opacity(0.6), radius:6)` and a two-tone Text composition. |
| Pill capsule controls | All controls have `border-radius: 999px`, blur backdrop, `rgba(255,255,255,0.06)` background | Menus are bare `.borderlessButton` with no chrome at all | Wrap each Menu/Button in `.padding(.horizontal,12).padding(.vertical,7).background(.ultraThinMaterial, in: Capsule()).overlay(Capsule().stroke(Color.white.opacity(0.08)))`. |
| MIDI/Output status pill | Pulse dot turns Apple system green `#34c759` with a glow when connected | No status pill in this app's domain (it shows an output picker label instead) | The Swift app's analog is "device bound." When `appState.selectedDeviceUID != nil`, render the picker pill with a green `Circle().fill(Color(red:0.20, green:0.78, blue:0.35)).shadow(color:.green, radius:6)` indicator on the left. |
| Typography | SF Pro Display 13–14px, weight 600 brand / 400–500 controls, `letter-spacing: -0.01em` | Mostly system font; PANIC button uses `.semibold` 11pt; brand is 14/semibold — close but no `.tracking` is applied consistently | Set `.font(.system(size: 14, weight: .semibold, design: .default))` (this *is* SF Pro Display on macOS) on all top-bar text and apply `.tracking(-0.13)` (the equivalent of -0.01em at 13pt). |
| PANIC button | Doesn't exist in prototype; prototype's analogue is the "Enable audio" toggle that turns green when on | Big red rounded-rect "PANIC" — fine to keep but it's currently the dominant accent and breaks the grayscale-monochrome contract | Either: (a) reduce to icon-only `xmark.octagon.fill` in red, OR (b) keep the pill but use the same Apple system red `Color(red:1.0, green:0.27, blue:0.23)` as the mute button so the palette is consistent. |
| Master fader | 140px native `<input range>` with label / tabular-nums readout | Native SwiftUI `Slider` — fine, but the readout uses `.monospaced` which on macOS is SF Mono not SF Pro tabular-numerics | Use `.monospacedDigit()` instead of `design: .monospaced` so digits are tabular but the rest of the type stays SF Pro. |

---

## 3. Channel strips

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Ring color stripe at top | 3pt rounded bar in the ring's exact gray, opacity 0.85 (full opacity + 4pt when selected) | Present but uses `Color(white: 0.5 + zone * -0.08)` which doesn't match the exact ring grays | Use the same hex palette: `[#f0f0f0, #b8b8b8, #7a7a7a, #3a3a3a, #0d0d0d]`. For the Feet stripe (almost black), add a 0.5pt white outline so it's visible against the dark rail. |
| Name typography | `font-weight: 600`, sentence case "Head" | "Head" semibold 13pt — correct. "Root" should be **"Butt"** to match the prototype, OR the prototype should be updated; pick a canonical naming convention | Rename `zoneNames[3]` from "Root" to "Butt" *or* update CLAUDE.md to declare "Root" as the canonical name. The prototype uses "Butt"; CLAUDE.md says "root." Reconcile. |
| Channel sub-label | `Ch 1 · 880 Hz` (channel + center frequency) in 11pt label-3 tabular | `Ch 1` only, monospaced | Add the zone's resonant frequency (head 880, heart 330, belly 174, butt 87, feet 41 Hz) sourced from the engine's crossover/band config. Use `.monospacedDigit()` not `.monospaced`. |
| Vertical fader | Full-height vertical native `<input range>` 24px wide | SwiftUI `Slider` is **horizontal** in your code (`Slider(value:…)` defaults to horizontal); only the meter is tall — the fader sits beside it horizontally on a tiny 28pt strip | SwiftUI has no built-in vertical slider. Either: (a) `Slider().rotationEffect(.degrees(-90)).frame(width: idealHeight, height: 24)` then re-frame with `.frame(width:24, height: idealHeight)` in a parent — fragile. (b) Better: `NSViewRepresentable` over `NSSlider` with `.isVertical = true`. (c) Cleanest: roll your own `VerticalFader` in a `GeometryReader` with `.gesture(DragGesture)` — gives you full visual control and matches the prototype's white-accent track. |
| Live meter | 6pt-wide capsule, white-gradient fill, height = level%; quick attack / slow decay tied to spectrum analyzer | Present, 8pt wide, drives off `snapshot.zoneRMS(z) * 4` — close but multiplied gain is too aggressive and decay is instant (no smoothing) | Match width to 6pt. Apply attack/release smoothing in a `@State` (k=0.55 up, 0.10 down). Replace the flat `Color.white.opacity(0.85)` with a `LinearGradient(colors:[.white.opacity(0.55), .white.opacity(0.85), .white], startPoint:.bottom, endPoint:.top)`. |
| M / S / Play | Three separate pill buttons. Mute = Apple red `rgba(255,69,58,0.85)` when active. Solo = Apple yellow `rgba(255,214,10,0.92)` with **black** text when active. Play = transient `.hot` state that flashes white | Two buttons: M (red) + ø polarity (yellow). **No Solo, no Play pad.** Stepper for trim instead | (a) Add Solo button — `appState.zoneSolo: [Bool]` + apply-mute-solo logic ("dim other strips at 0.32 opacity if anyone is solo"). (b) Add Play pad below — single tap fires the zone. (c) Keep ø polarity, but split into a separate row so M/S/Play is a clean 3-up. (d) Replace the Stepper with a draggable trim numeric (Stepper is iOS-feeling and breaks the macOS Pro-audio idiom). |
| Solo dimming | Strips with `.solo-dim` go to 32% opacity when another strip is solo | Not implemented | When `zoneSolo.contains(true)`, apply `.opacity(zoneSolo[z] ? 1.0 : 0.32)` per strip. Animate with `.animation(.easeInOut(duration:0.2), value: zoneSolo)`. |
| Tabular numerics | All number readouts use `font-feature-settings: "tnum" 1` | `design: .monospaced` (uses SF Mono) — readable but stylistically off | `.monospacedDigit()` modifier on all `Text` showing numbers. Keeps SF Pro for letters, monospaces only digits. |
| Strip dividers | Hairline `rgba(255,255,255,0.08)` between strips, 16pt inset top/bottom | `Divider().opacity(0.2)` — too dark and full-height | Replace with `Rectangle().fill(Color.white.opacity(0.08)).frame(width:1).padding(.vertical,16)`. |
| Selected-strip background | Strip gets `rgba(255,255,255,0.04)` background when its band is hovered/selected | Not implemented | Bind to the same `selectedZone` state from §1. `.background(selectedZone == z ? Color.white.opacity(0.04) : .clear, in: RoundedRectangle(cornerRadius:10))`. |

---

## 4. Surfaces & materials

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Top bar blur | `backdrop-filter: blur(28px) saturate(180%)` | None | `NSVisualEffectView` with `material = .headerView` (or `.menu` for stronger blur). |
| Right rail blur | `rgba(20,20,22,0.55)` + `blur(40px) saturate(180%)` | Implicit black background, no blur | `NSVisualEffectView` with `material = .sidebar` for the entire rail. |
| Hairline dividers | `1px solid rgba(255,255,255,0.08)` between sections | `Divider().opacity(0.4)` — too prominent | Replace global `Divider()` calls with `Rectangle().fill(Color.white.opacity(0.08)).frame(height:1)` (or width 1 for verticals). |
| Window background | True black `#000` with a soft body radial wash for the blur to bite into | `Color.black.opacity(0.95)` — and the window itself has its default opaque chrome | Set `NSWindow.isOpaque = false`, `backgroundColor = .clear`. Then in SwiftUI: `Color.black.background(RadialGradient(colors:[Color(white:0.08), .black], center:.topLeading, startRadius:0, endRadius:600))`. Apply via `.background(WindowAccessor { … })` representable. |
| Selection / focus halo | Bands and dots get drop-shadow glows | Stroke + shadow on the outer band only | Apply `.shadow(color: ringColor.opacity(0.4 * pulse), radius: 8 + 24 * pulse)` per band. Note: SwiftUI's `.shadow` on a `Path` inside `Canvas` is what your code does — that's fine, just tune values. |

---

## 5. Typography

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Default family | SF Pro Display via `-apple-system` | System default (SF Pro on macOS) — correct by accident | Make explicit: `.font(.system(size: …, design: .default))` — `.default` resolves to SF Pro Display ≥20pt and SF Pro Text below. Sufficient. |
| Base size | 13px body | Mixed 11/12/13 — close | Standardize to a 4-step scale: 11 (caption / numerics), 12 (secondary labels), 13 (primary), 14 (brand). Define a `Font` extension. |
| Letter-spacing | `-0.01em` everywhere | `tracking(-0.2)` on brand only | Apply `.tracking(-0.13)` (which is -0.01em at 13pt) at the root via a `.environment(\.font, …)` won't work for tracking — apply per `Text` or via a `View` extension. |
| Sentence case | "Head", "Heart", "Master", "Mute", "Solo", "Play" | "PANIC" is uppercase | Change "PANIC" → "Panic" or icon-only. The only ALL CAPS in the prototype is the SVG ring labels (which Swift doesn't even render — they're absent from `OctagonView`). |
| Ring labels in stage | Prototype renders "HEAD"/"HEART"/etc. as text *inside* each band on the SVG (commented out in the JS but the CSS supports it — currently disabled in the prototype) | Not present | Decision: skip. Prototype itself doesn't render them. |

---

## 6. Interactivity

| Aspect | Prototype | Swift today | Fix |
|---|---|---|---|
| Keyboard 1–5 fires rings | `keydown` listener maps `1..5` to `triggerRing` | None | Add a `.background(KeyboardListener { key in if let z = "12345".firstIndex(of: key)?.utf16Offset(in:"12345") { appState.triggerRing(z) } })` representable, OR use `.onKeyPress(.init("1")) { appState.triggerRing(0); return .handled }` (macOS 14+ SwiftUI). |
| Hover tooltip | Vibrancy tooltip (`backdrop-filter: blur(40px)`) showing channel/freq/tone/noise/decay/volume/status, with hint text "Click to play. Double-click to mute. Scroll to set volume." | None | SwiftUI `.popover(isPresented: hovered)` is heavyweight. Better: a custom `.overlay` with a translucent panel that follows mouse position via `.onContinuousHover { phase in … }` (macOS 13+). Use `.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius:10))` with `.overlay(RoundedRectangle().stroke(Color.white.opacity(0.10)))` and a soft `.shadow(radius:32, y:12)`. |
| Double-click ring → mute | `dblclick` on band toggles mute | Not wired | See §1 row "Double-click → mute." |
| Scroll wheel on ring → volume | `wheel` event adjusts vol ±4 | Not wired | See §1 row "Scroll wheel → volume." |
| Trigger pad on strip | Pad with hot-flash animation | Stepper for trim instead | Add a `Play` pad: `Text("Play").padding(.vertical,13).frame(maxWidth:.infinity).background(isHot ? Color.white : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius:10)).foregroundColor(isHot ? .black : .secondary).scaleEffect(isHot ? 0.98 : 1)`. Drive `isHot` via `.onTapGesture` + `withAnimation { isHot = true }; DispatchQueue.main.asyncAfter(0.2) { isHot = false }`. |
| Connect-status pulse | Green dot + glow when MIDI device connected | No equivalent for output device binding | See §2 row "MIDI/Output status pill." |
| Animations | Apple-feel ease `cubic-bezier(0.32, 0.72, 0, 1)` on all transitions, 120–200ms durations | No explicit animations | SwiftUI: `Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.16)` — bind to a constant and apply via `.animation(_, value:)` on hover/select/active state changes. |

---

## 7. Other gaps visible in the prototype but missing from the screenshot

1. **No "Enable audio" toggle button** — the prototype gates audio rendering behind an explicit gesture; Swift app starts the engine implicitly when a source binds. Probably fine for native, but the source picker should at least visibly *confirm* "Audio: on / off."
2. **No spectrum-driven multi-band lighting** — the prototype's analyser distributes the *master output* spectrum across all 5 bands so even a single source lights up multiple zones. The Swift app shows per-zone RMS but the engine needs to also publish per-band-of-interest energy so the visualizer matches the prototype's "audio is distributed across the visualizer" feel. This is an *engine* gap as much as a UI gap — `MeterStore` currently exposes only zone RMS, not the analyser-band energies the prototype computes from `RING_BANDS`.
3. **No status footer text styling** — the bottom-of-rail status line ("Grant Screen Recording permission, then try again") is plain secondary text crammed against the bottom edge. In the prototype this is the tooltip's hint row, not a permanent UI element. Consider promoting status to a transient `Toast` that fades after 4s instead of a permanent footer.
4. **Output-device picker shows only "Select output…"** in the screenshot — that's a runtime-empty state; not a gap, just a reminder that empty-state copy should match prototype tone ("No outputs found — connect an interface" rather than a quiet placeholder).
5. **No focal point on initial load** — the prototype's central white Feet dot is an obvious "press me first" focal point. In Swift, the inner zone is just the smallest octagon, with no contrast against the ones around it. Restoring the prototype's true filled-white center disc (radius 110) plus the central r=22 white dot fixes this in one move.

---

## Summary

The Swift port nailed the *skeleton* (top bar / two-pane split / 5 channel strips) but is missing every layer of the prototype's *finish*: materials, transducer dots, equal-width geometry, pulse animations, hover/click/scroll/key interactivity, the pill control language, the exact gray ramp, and the tooltip surface. None of these are deep — most are 5–30 line additions to the existing files. The two genuinely architectural items are:

1. A reusable `NSVisualEffectView` SwiftUI bridge for backdrop blur (used by top bar, right rail, and tooltips).
2. Either a vertical slider bridge (`NSSlider` representable) or a custom `VerticalFader` view — SwiftUI has no native vertical slider on macOS, and this is the single biggest visual mismatch in the channel strips.

Once those two are in place, the rest is property-tuning and wiring `selectedZone` / `pulse[z]` / `triggerRing(z)` state through the existing view hierarchy.
