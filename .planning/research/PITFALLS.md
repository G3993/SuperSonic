# Pitfalls Research

**Domain:** Permanent macOS-native multi-channel haptic sound-bed installation, unattended kiosk in a public venue
**Researched:** 2026-04-25
**Confidence:** HIGH for AVAudioEngine/ScreenCaptureKit failure modes (well-documented in Apple forums and the pro-audio Swift community); HIGH for vibroacoustic safety (literature is consistent); MEDIUM for venue-installation electrical pitfalls (depends on the specific room build at The School)

> **What this document is for.** This is the catalog of "things that will go wrong specifically in this product" — not a generic list of audio-engineering mistakes. Every pitfall includes a roadmap-phase tag (Phase 0–8) so the roadmap can wire prevention into the right phase's success criteria. Pitfalls are grouped by failure surface, ordered roughly by severity within each group. Severity = a combination of likelihood × consequence-on-the-bed. **Read this before any phase whose tag appears below.**

---

## Critical Pitfalls

### Pitfall 1: ScreenCaptureKit silently captures nothing when the source is DRM-protected (Apple Music HLS, some Netflix/streaming clients)

**What goes wrong:**
The operator hits play on Apple Music, the SoundTemple meters stay flat, the bed stays silent. No error, no exception, no log line — `SCStream` happily delivers `CMSampleBuffer`s of pure silence (zero samples) for the duration of the protected content. The operator concludes the app is broken.

**Why it happens:**
Apple's macOS audio path applies content-protection muting at the system mix level for DRM streams (Apple Music's HLS encrypted streams in particular, certain protected video). ScreenCaptureKit captures the *post-DRM* mix, which is silence. Spotify, YouTube web, local files, and unprotected sources work fine — the operator may build the wrong mental model from a successful test on Spotify.

**How to avoid:**
- Detect "captured stream is silence for >N seconds while the source app reports playing" and surface a specific operator banner: *"This source appears to be DRM-protected. Try Spotify, YouTube, or a local file."*
- During Phase 2, build a known-bad-source test plan (Apple Music protected track, Tidal MAX, Netflix) and document which sources work in the install runbook.
- Default the venue's "house playlist" pattern to Spotify and local files. Document Apple Music as "may not work; use Spotify."

**Warning signs:**
Capture present (the `SCStream` is delivering buffers, byte counts non-zero), all sample values are 0.0 or below -90 dBFS RMS for several seconds while the system Now Playing reports an active track.

**Phase to address:** Phase 2 (Capture + ring buffer) — wire silence-on-active-source detection into the capture node from day one.

---

### Pitfall 2: ScreenCaptureKit TCC permission prompt blocks unattended boot

**What goes wrong:**
The Mac mini reboots after a power cycle. The app launches via LaunchAgent. The first call to `SCShareableContent.current` triggers the macOS Screen Recording permission prompt — but there is nobody at the venue to click "Allow." The app sits behind a modal system dialog the operator cannot see (because the kiosk is full-screen and the dialog is above it but invisible until the user approves something). The bed never plays.

**Why it happens:**
The TCC (Transparency, Consent, Control) database can be reset by macOS upgrades, by Migration Assistant, by certain disk repairs, and by a deliberate `tccutil reset ScreenCapture`. Once reset, every entitled app must re-prompt. The prompt is an OS-level alert; the app cannot suppress or pre-approve it from within itself.

**How to avoid:**
- During install, grant Screen Recording explicitly via System Settings → Privacy & Security → Screen Recording → enable for SoundTemple.app — do not rely on first-run prompt.
- Add a Phase 0 boot self-check that calls `CGPreflightScreenCaptureAccess()` before starting the audio engine. If access is missing, render a calm, full-screen "Service required — call [installer]" screen with a QR code linking to the installer's number. Do NOT attempt to capture, and do NOT pop a system dialog (it will be invisible behind the kiosk).
- Document in the install runbook: after every macOS update, verify Screen Recording permission for SoundTemple.app survives.
- Avoid macOS upgrades on the deployment Mac (already covered by R10 in FEATURES.md).

**Warning signs:**
Boot succeeds, kiosk UI appears, but capture buffers never arrive. Logs show a `SCStreamError` or no `SCStream.startCapture` callback within 5 s of attempted start.

**Phase to address:** Phase 0 (Kiosk shell) — self-check for permission BEFORE Phase 2 capture is attempted.

---

### Pitfall 3: Channel map silently drifts after the audio interface is unplugged and replugged

**What goes wrong:**
A cleaner bumps the MOTU's USB-C cable. macOS re-enumerates the device. AVAudioEngine's output node re-binds, but the `auAudioUnit.channelMap` we set at startup is reset to the device default (often 1:1 stereo). Now the operator's "head" fader drives the feet transducer, "feet" drives nothing, and the room sounds wrong in a way the operator cannot diagnose. Worst case: the feet shaker (subwoofer-grade) gets a high-frequency signal at the level intended for the head transducer, which can damage it.

**Why it happens:**
Core Audio HAL device-disconnect/reconnect events fire `AVAudioEngineConfigurationChangeNotification`. AVAudioEngine pauses and restarts internally, but `channelMap` is an AU property that is NOT automatically re-applied on the new device instance. Many tutorials set the channel map once at engine startup and assume it persists.

**How to avoid:**
- Subscribe to `AVAudioEngineConfigurationChangeNotification` and `kAudioHardwareDeviceClassID` HAL property listeners. On every event, re-validate the device, re-set the channel map, and re-verify by playing a brief inaudible check tone (-50 dBFS, 1 kHz, 50 ms) on each channel through a sink-tap loopback if available.
- Pin the audio interface by UID, not by name (multiple MOTUs share the name "UltraLite mk5"; UID is unique per unit).
- Surface a banner in the operator UI when the device disappears — never silently re-route to built-in speakers.
- Build a "verify channel map" check in Phase 1 that runs at engine startup AND on every reconnect.

**Warning signs:**
Operator reports "the bed feels weird tonight." Channel calibration mode (T11) plays the wrong zone. Logs show a configuration-change notification not followed by a channel-map re-application log line.

**Phase to address:** Phase 1 (5-channel test-tone out) — channel-map persistence is part of "5-channel out works" not a Phase 8 polish item. Re-test in Phase 8 (Hardening) under deliberate cable-pulls.

---

### Pitfall 4: Audio interface falls back to built-in speakers when MOTU disappears mid-session

**What goes wrong:**
Same trigger as Pitfall 3 (USB bump, brief power glitch on the interface). AVAudioEngine restarts. macOS picks the next available output device — which is the Mac mini's built-in speakers or HDMI audio out to the visualizer monitor. The operator's audio now blasts out of the visualizer screen's tinny speakers at full system volume in front of eight eyes-closed guests. Or worse, the system thinks it's outputting to a 2-channel device and the channel map collapses unpredictably.

**Why it happens:**
Default Core Audio failover behavior — when the preferred output device disappears, the system picks any available device. AVAudioEngine inherits this. Without an explicit guard, the engine will start producing output on the wrong device.

**How to avoid:**
- On detecting that the configured MOTU UID is no longer available, IMMEDIATELY: pause the engine, mute all software channels, and switch the operator UI to a "Audio interface disconnected — reconnect to resume" state.
- NEVER auto-fail-over to any other device. The bed plays on the MOTU or it plays nowhere.
- HDMI audio output to the visualizer monitor: explicitly disable. The visualizer is silent; only the MOTU drives audio.
- In Phase 8 hardening, deliberately yank the USB cable mid-session and verify the room goes silent within ~200 ms with no spurious sound elsewhere.

**Warning signs:**
A test with the cable yanked produces sound from anywhere other than the transducers. Any log line involving `AVAudioOutputNode` switching to a device other than the MOTU UID.

**Phase to address:** Phase 1 (5-channel out) for the prevention; Phase 8 (Hardening) for the cable-yank stress test.

---

### Pitfall 5: Real-time render block performs a Swift runtime call and glitches under load

**What goes wrong:**
Every few minutes, the bed produces an audible click, glitch, or brief silence — usually triggered by something the UI just did (preset load, song change, meter update spike). Sounds like dropped buffers but the buffer-size is fine. The glitches are intermittent and don't reproduce reliably in dev because dev has spare CPU cycles.

**Why it happens:**
Inside an `AVAudioSourceNode` or `AVAudioSinkNode` render block, Swift code performed something that took an unbounded time on the audio thread: a method dispatch through an existential protocol, an `as?` cast, an `Array.append` (allocates), an `os_log` (acquires a lock internally), a `String` interpolation, an `Optional` chain that triggered a retain/release. Any one of these can cause the audio thread to block long enough for the HAL to underrun.

**How to avoid:**
- Mark every render closure with `// MARK: REAL-TIME — NO ALLOC, NO LOCKS, NO SWIFT RUNTIME` (already in STACK.md).
- Use `@inline(__always)` and `UnsafeMutableBufferPointer` for all sample buffers; never `Array<Float>`.
- Pre-allocate ALL state at engine startup. No allocations after `engine.start()`.
- Audio-thread → UI thread: use a lock-free SPSC ring buffer (TPCircularBuffer or a pure-Swift equivalent). Never `DispatchQueue.async`.
- Logging from the audio thread: write a small fixed-size struct to a lock-free queue, drain on a background thread.
- Periodically run with the Time Profiler in Instruments → Audio template, looking for any sample on the audio thread that touches `swift_retain`, `swift_release`, `objc_msgSend`, or `malloc`.
- Build a deliberate "torture test" in Phase 3: hit every UI control rapidly while a song plays, listen for clicks.

**Warning signs:**
Intermittent clicks correlated with UI activity. `AVAudioEngineErrorIORequestRendered` callbacks. Console messages from CoreAudio about "took too long" or "missed deadline."

**Phase to address:** Phase 3 (Band split + DSP) is when render blocks first do meaningful work; the discipline must be present from the first source/sink node. Re-verify in Phase 8.

---

### Pitfall 6: Sample-rate mismatch between captured stream and engine output causes pitch shift

**What goes wrong:**
The operator plays a song from Apple Music; the bed plays it back at 96% pitch (a quarter-tone flat). Or worse, the bed plays at the right pitch initially then drifts over a 30-minute session. Operator says "this song sounds wrong tonight" and cannot articulate why.

**Why it happens:**
ScreenCaptureKit delivers `CMSampleBuffer`s at whatever rate the system mix is operating (often 48 kHz on macOS). The MOTU may be set to 44.1 kHz (or 96 kHz) in Audio MIDI Setup. AVAudioEngine does NOT automatically resample between captured input and engine output unless we explicitly insert an `AVAudioConverter` or run an `AVAudioMixerNode` in between with format conversion. A naive pipeline that pulls samples at one rate and writes them at another produces clock-mismatch artifacts: pitch shift, drift, and eventually buffer underrun/overrun.

**How to avoid:**
- Read both rates at engine startup: capture format from `CMSampleBuffer.formatDescription`, output format from `engine.outputNode.outputFormat(forBus: 0)`.
- ALWAYS insert an `AVAudioConverter` (or use a mixer node with explicit format conversion) between capture and band-split, even if the rates currently match — they may not match on a different macOS version or after the user changes Audio MIDI Setup.
- Lock the MOTU to 48 kHz in Audio MIDI Setup as part of install, and document this; build a startup check that warns if the MOTU is not at 48 kHz.
- Build a Phase 2 test: deliberately set the MOTU to 44.1 kHz, verify pitch-correct playback; set to 96 kHz, verify; restore to 48 kHz.

**Warning signs:**
A reference tone from the source (e.g., a 440 Hz file) measures at the wrong frequency at the transducer output. Drift over a long session. Repeated buffer underruns in `os_log`.

**Phase to address:** Phase 2 (Capture + ring buffer) — sample-rate handling is part of "capture works" not a polish item.

---

### Pitfall 7: Adjacent-zone phase cancellation kills the low end of the bed

**What goes wrong:**
The feet zone (sub) and root zone (low bass) crossover in the 80–120 Hz region. If the transducers driving these adjacent zones receive correlated, coherent low-frequency content with even slightly different phase (which they will, because of the band-split filters), they can phase-cancel where they meet — producing a low-end "dead spot" exactly where guests' tailbones rest. The bed feels thin in the body when measured against what the operator hears in headphones.

**Why it happens:**
Linkwitz-Riley 4th-order crossovers are designed to be phase-coherent at the crossover frequency, so the *acoustic* sum is flat — but transducers coupled into a shared wooden bed structure are NOT in free space. They couple mechanically through the bed. Two transducers 30 cm apart, both producing 90 Hz with a 90° phase relationship from a non-coherent crossover (or with delays from cable lengths or amp latency variations), will reinforce in some places and cancel in others. The feet/root crossover is the most exposed because both drive low frequencies that travel far through wood.

**How to avoid:**
- Use 4th-order Linkwitz-Riley crossovers between bands (LR4 sums to flat magnitude with 360° phase relationship — both channels aligned).
- Calibration phase MUST include a "low-end interaction" check: play a sweep through the feet+root pair simultaneously with a small accelerometer or microphone on the bed surface at the boundary, looking for nulls.
- During install, allow per-channel polarity flip (T12 in FEATURES.md is set-once gain trim — extend to include polarity).
- Adjust transducer placement during the bed build so that no guest's body sits exactly between the feet and root transducers (already implicit in the octagonal layout, but verify during install).
- Document the expected crossover behavior in the install runbook and verify on the actual bed before opening doors.

**Warning signs:**
The operator says "this song should hit harder than it does." Guests in specific positions on the bed report a different experience than guests in other positions ("I felt nothing in my hips"). A swept sine through feet+root reveals a notch in the response.

**Phase to address:** Phase 5 (Limiter + safety) — co-located with safety because crossover/phase is part of "the bed actually does what it claims." Calibration tooling in Phase 4 should expose polarity per channel.

---

### Pitfall 8: Sustained over-driving of bass-shaker transducers damages them silently

**What goes wrong:**
A bright track gets loaded; the operator slides Master to 90% to test; nobody is on the bed. The bed produces an audible mechanical "buzzing" or "clicking" at the feet zone. Operator turns it down. Six weeks later, the feet transducer's voice coil has bottomed out from cumulative thermal damage, the bed feels weak in that zone, and replacing the transducer requires a service trip.

**Why it happens:**
Bass shakers (Dayton BST-1, Earthquake Q10B, Clark Synthesis) have very limited excursion. Sub-bass content (20–40 Hz) at high power demands huge cone displacement. Without a low-cut filter, *DC* and sub-Nyquist content can drive the voice coil into mechanical extremes even at modest electrical levels. Without an RMS limiter, sustained high-power passages cook the voice coil thermally before any audible distortion warns the operator.

**How to avoid:**
- High-pass filter (HPF) before the feet channel at the lowest frequency the transducer is rated for (typically 20 Hz; check the spec sheet for the actual unit). This is non-negotiable.
- Low-pass filter (LPF) for the feet channel at the band crossover (~90 Hz) — already part of the band split, but verify the slope is steep enough (LR4 minimum) that high-frequency leakage is below the transducer's HF derating point.
- True-peak limiter at -3 dBFS minimum on every channel (T13 / S1 in FEATURES.md).
- RMS limiter sized to the *transducer's* sustained-power rating, not just the amp's max output (S2). Use the manufacturer's 1-hour continuous power spec, not peak.
- Operator UI shows the limiter is engaging (the ceiling line in D11) — if the operator sees the meter is pegged against the ceiling for a full song, they'll know to back off.
- Calibration phase plays a stress test (60 s of full-band pink noise at the limiter ceiling) on each channel; if the transducer makes any mechanical noise, the install is wrong.

**Warning signs:**
Mechanical buzzing/clicking from a transducer. The transducer feels hot to touch (>50°C). Visible cone movement that hits the suspension limit. A specific zone gradually feels weaker over weeks of use.

**Phase to address:** Phase 5 (Limiter + safety) — HPF, LPF, peak and RMS limits are all part of the "safety brick."

---

### Pitfall 9: Vibroacoustic exposure exceeds therapeutic window — guests feel nauseous or disoriented

**What goes wrong:**
A guest sits up halfway through a session and says they feel sick. They walk out. Word reaches the venue that "the new thing makes people queasy." The bed is fine; the *exposure* was wrong — likely sustained 30+ Hz at high amplitude, which can produce vestibular-style symptoms (motion sickness, disorientation) in susceptible individuals.

**Why it happens:**
Whole-body vibration in the 4–8 Hz range strongly couples to the human resonance and can produce nausea / motion-sickness responses. Even outside that range, sustained sub-bass at high amplitude can disorient vestibular-sensitive people. Without an RMS-time-window limiter (not just instantaneous peak limiting), the bed can deliver a session-cumulative dose well past the therapeutic envelope. This is what the audience profile system (T9, S2) is for, but it can be defeated by an operator pushing past Sensitive ceilings.

**How to avoid:**
- The Sensitive profile's ceiling MUST be conservative — biased toward "too quiet" for most audiences, because the cost of a nauseous guest is much higher than the cost of a "soft" session.
- Pre-session contraindications card (S5) — confirm no vestibular issues, no recent inner-ear infection, no first-trimester pregnancy, no propensity to motion sickness — surface this language explicitly.
- Auto-fade the master down by 10% if the bed has been at >85% RMS limit for >5 minutes continuous in Sensitive profile (a session-dose governor, not just an instantaneous one).
- Document a "what to do if a guest feels sick" runbook for venue staff: panic stop, fade lights up, water, sit upright, no apologies that imply the bed is dangerous (it isn't, when used correctly), follow-up.
- Do NOT design 4–8 Hz content into the band split. Our feet zone is 20–90 Hz; the HPF at 20 Hz is part of this defense.

**Warning signs:**
Any guest report of nausea, disorientation, or dizziness during or after a session. Operator reports of feeling unwell themselves while testing at high levels (operators are exposed too).

**Phase to address:** Phase 5 (Limiter + safety) for the technical limits; Phase 6 (Presets) for the Sensitive ceilings; Phase 4 (Operator UI) for the contraindications card.

---

### Pitfall 10: Operator can't tell why a song "feels off" — and panics

**What goes wrong:**
A guest opens their eyes and says "this isn't working." The operator looks at the UI: meters are moving, master is at 70%, profile is Standard. Nothing is obviously wrong. The operator doesn't know whether to push a fader, switch the profile, skip the song, or apologize. The situation escalates while the operator hesitates.

**Why it happens:**
The operator's mental model of "what is causing what right now" is incomplete. The UI shows *what's playing* but not *why it sounds the way it does*. Spectral content that's dark on feet looks identical on the meter to spectral content with feet present — both meters will register based on the master level. Without surfacing the source-content shape, the operator is debugging blind.

**How to avoid:**
- The spectral-distribution display (D3 in FEATURES.md) is non-negotiable. The operator must SEE which zones the captured song actually has energy in — not just the post-band-split meter level.
- A visible "song pre-band-split RMS" per band, placed adjacent to the post-zone meter, lets the operator say "this song has no sub content at all — let me push feet up or move on."
- Build a brief "if the song has X, do Y" cheat-sheet visible on the service-mode help screen: thin in feet → push feet +3 or skip; harsh in head → pull head back; muddy in belly → switch to Sensitive.
- Phase 4 operator UI must be tested on a real operator, not a developer, with three real songs of different character (one full-range, one acoustic, one bass-heavy electronic). Watch what the operator does when one feels wrong.

**Warning signs:**
Any operator session where the operator says "I didn't know what to do." Operator reaches for the master fade-to-silence (T16) instead of a per-zone correction.

**Phase to address:** Phase 4 (Meters + operator UI) — the spectral display and adjacency to per-zone meters is core to this phase, not polish.

---

### Pitfall 11: macOS auto-update reboots the kiosk during a Friday night session

**What goes wrong:**
At 8:47 PM on a Friday, mid-session, the screen blanks. The bed goes silent. macOS is installing a security update. The operator sees a progress bar, then a login prompt. The Mac restarts five minutes later, the app boots back, but eight people just spent five minutes lying on a silent bed in confused silence.

**Why it happens:**
macOS automatic software update is enabled by default. Apple has on multiple occasions force-installed security updates regardless of user "later" clicks. macOS has shipped updates that broke ScreenCaptureKit between versions (15.0 → 15.1) — even if the update succeeds, the next boot may not capture audio.

**How to avoid:**
- DISABLE automatic updates on the deployment Mac (System Settings → Software Update → Automatic Updates → all OFF).
- Set the kiosk user to non-admin (cannot install updates).
- The admin user (used only for service mode) is not auto-logged-in.
- Pin the macOS version (target 15.1+, freeze it). Do NOT update macOS without first testing on a parallel Mac.
- Document a "macOS update procedure" in the install runbook: only during scheduled maintenance windows, only after testing on a duplicate machine, never on a Friday.
- Build a Phase 0 startup check that logs the macOS version on every boot — so we can see in logs if the OS changed without our knowledge.

**Warning signs:**
The operator reports a session interrupted by an OS prompt. The system logs show an "Update Installed" event. The macOS version reported in our app logs has changed.

**Phase to address:** Phase 0 (Kiosk shell) — kiosk lockdown includes OS update suppression; verify in Phase 8 (Hardening) by examining the settings.

---

### Pitfall 12: Mac mini overheats in concealed rack and throttles the audio thread

**What goes wrong:**
Six weeks after install, the bed starts producing intermittent glitches during long sessions but not at the start of a session. CPU profiling shows the audio thread is fine when cool, glitching when warm. Mac mini sits in a concealed wooden cabinet with no ventilation; ambient cabinet temperature climbs over a 90-minute session and the M-series chip throttles to protect itself.

**Why it happens:**
M-series Mac minis run cool under most loads but require some airflow. A concealed rack with no vents traps heat. Audio DSP on the audio thread is light but constant; when the chip throttles, the audio thread loses budget and underruns occur. The PROJECT.md constraint "hidden hardware: only the bed and the screen are visible" sets up exactly this trap.

**How to avoid:**
- Specify ventilation in the install rack design — at minimum, 50 cm² of passive vent area top and bottom, ideally a quiet 80mm fan running at <1000 rpm.
- Place the Mac mini on rack rails with airflow above and below, not directly on a wooden shelf.
- Monitor chip temperature (`pmset` / SMC temperature reads) and log it every 5 minutes. Surface in service mode.
- Phase 8 hardening: run a 4-hour playback stress test in the actual install rack at expected venue room temperature; measure chip temp and check for any audio dropouts.

**Warning signs:**
`thermal_pressure` events in the system log. Audio underruns correlated with time-since-boot or session duration. The chassis is warm/hot to touch through the cabinet door.

**Phase to address:** Phase 8 (Hardening) — but the install rack design must accommodate this from the start, so flag it during venue-build coordination as well.

---

### Pitfall 13: Display sleep blanks the operator UI mid-session and the touch monitor doesn't wake on touch

**What goes wrong:**
The operator steps away from the touch monitor for 10 minutes during the peak segment. Display sleep kicks in. The operator returns, taps the screen — nothing. Has to wiggle the mouse (there isn't one) or hit a key on the kiosk's keyboard (which is hidden in the rack to prevent guests touching it). Meanwhile guests are watching the operator scramble.

**Why it happens:**
macOS display sleep is independent of system sleep. Touch monitors connected over HDMI/USB-C are seen as displays + USB HID devices, but display sleep does not always wake on touch — a display-sleep wake requires a HID event AT the touch screen, which depends on whether macOS treats the touch screen as a wake-eligible device.

**How to avoid:**
- Disable display sleep on the kiosk Mac (System Settings → Lock Screen → Turn display off when inactive: Never, OR `caffeinate` the kiosk app while it's active).
- Use `IOPMAssertion` (or the modern `NSProcessInfo.beginActivity(options: .idleDisplaySleepDisabled, ...)`) to programmatically prevent display sleep while the operator UI is showing.
- Verify the touch monitor wakes on touch in the Phase 0 install acceptance test — yank the cable on the screen, plug back in, touch screen, confirm UI returns immediately.
- Run a screen-saver-suppression `IOPMAssertion` even if display sleep is "off" — some macOS versions still trigger Energy Saver overrides.

**Warning signs:**
Operator reports having to "wake up" the screen. The screen is dark when the operator returns from a brief absence.

**Phase to address:** Phase 0 (Kiosk shell) — display-sleep suppression is part of "kiosk shell."

---

### Pitfall 14: Ground loop hum through the audio interface produces a constant 60 Hz buzz at the feet

**What goes wrong:**
After install, the bed has a constant low buzz when no music is playing — particularly noticeable in the feet zone (because feet sits in the 60 Hz neighborhood). The buzz vanishes when the audio interface is unplugged from the Mac mini. The operator can't make it go away with software.

**Why it happens:**
Ground loops form when audio equipment is connected to AC power on different circuits or different ground references. The Mac mini, the audio interface, and the five amplifiers may each have their own AC ground; the difference between those grounds drives a 60 Hz current through the audio cables. Bass shakers reproduce this as audible mechanical hum at the feet zone (the closest band to 60 Hz).

**How to avoid:**
- Specify a single AC circuit (and ideally a single power conditioner) for ALL the install gear: Mac mini, audio interface, amps. Document in the install runbook.
- Use balanced (TRS or XLR) connections from the audio interface to the amps wherever possible — MOTU has TRS outputs; many shaker amps have unbalanced RCA inputs, so use ground-lift DI boxes if needed.
- Build a "noise floor" check into Phase 4 calibration — with no signal playing, sweep gain on each amp, listen/measure for any hum that increases with amp gain. Document the expected noise floor (in dBV at the transducer terminals).
- Test the install in the actual venue's electrical environment, not the dev workshop. Hum can appear in one room and not another.

**Warning signs:**
A constant low frequency buzz at idle. The buzz scales with amp gain (so it's not coming from the source). The buzz is loudest at the feet/root, quieter at head.

**Phase to address:** Phase 8 (Hardening) — but it's an install-time problem, so the install runbook must include a hum check before the install is signed off.

---

### Pitfall 15: Venue HVAC noise floor masks the sub-bass and the operator over-pushes

**What goes wrong:**
Tuesday afternoon: HVAC is off, the room is silent, the operator dials in a session and it sounds great. Friday night: HVAC is roaring, the operator can't *hear* the sub-bass content (the room is louder than the bed at 30 Hz), so they push the master up. Now the bed's overall level is 6 dB hotter than intended. RMS limiter starts engaging. The operator doesn't notice because the room masks everything. Guests feel the over-driven bed in their bones.

**Why it happens:**
HVAC noise is broadband but heaviest in the low frequencies — exactly where the bed lives. The operator calibrates by ear in a quiet room and unconsciously over-compensates when the room is noisy. The bed itself doesn't change; the operator's reference does.

**How to avoid:**
- Document target master/zone levels for each preset in the preset metadata, not just relative settings — calibrated against a known reference (e.g., "feet at 80 dB SPL at 50 Hz at 1 m from feet zone, measured with a sound level meter").
- Provide a one-button "verify reference level" in service mode — plays a calibration tone at a known electrical level; the operator with an SPL meter app on their phone can quickly check the room is producing the expected SPL.
- Train operators NOT to push past the limiter ceiling (the visible ceiling line, D11) regardless of how the room sounds.
- Consider an HVAC-noise compensation: a small reference microphone in the room measures the ambient noise floor, and the operator UI flags "ambient noise high — actual perceived level may be lower than felt level." This is more complex than v1 needs; document for v2.
- Schedule sessions for HVAC-off times where possible.

**Warning signs:**
Operator notes that "the bed feels different on Fridays." Limiter logs show frequent activation on busy nights but not quiet nights at the same preset.

**Phase to address:** Phase 5 (Limiter + safety) for the visible ceiling discipline; Phase 4 (Operator UI) for the SPL reference button; install runbook for the HVAC-off recommendation.

---

### Pitfall 16: Operator loads the wrong preset and nobody notices until the room is already wrong

**What goes wrong:**
The operator opens the preset picker, taps "Friday Intense" by mistake (wanted "Sensitive Seniors"). The bed comes up at much higher ceilings than intended. Older guests are visibly uncomfortable within the first minute. Operator scrambles to switch profile mid-session, which itself feels jarring.

**Why it happens:**
Preset names are similar in length, list view is dense, and the operator is rushed before doors. There is no confirmation step. There is no visible indicator on the running session that "this is the Sensitive preset" — the operator assumed, didn't verify.

**How to avoid:**
- Big confirm step on preset load: full-screen sheet showing "About to load: [Preset Name]. Profile: SENSITIVE. Master ceiling: 75%. Continue / Cancel."
- Persistent header on the operator UI during a session: "Active preset: Sensitive Seniors Evening" in a high-contrast band that the operator can see at a glance.
- Color-code the audience profile across the entire UI — Sensitive uses one accent color, Standard another, Intense another (without relying solely on color, also use shape/icon).
- Default the picker to "no preset selected" — operator MUST pick before audio plays. Don't load the most recent preset on boot.
- The pre-session contraindications card (S5) doubles as a "are these the right settings for the room?" gate.

**Warning signs:**
Any session where the operator changes profile mid-session — investigate whether the wrong preset was loaded. Audit logs (D16) for preset-load events.

**Phase to address:** Phase 6 (Presets) — confirmation flow is part of preset model, not polish.

---

### Pitfall 17: Calibration drift over weeks goes undetected — channel labels become wrong

**What goes wrong:**
Three months after install, an amp is replaced after a hardware fault. The technician swaps the cabling but ties channel 1 (head) to the wrong amp input. SoundTemple still believes channel 1 = head; in reality, the head signal now drives the heart transducer. The calibration file says it's fine. Nobody runs the calibration check after the swap. Weeks pass with subtly-wrong sessions.

**Why it happens:**
Calibration is a one-time install activity by default. There's no recurring "verify wiring is still right" pattern. Cable swaps during maintenance are easy to get wrong.

**How to avoid:**
- Channel calibration mode (T11) is a quick 60-second routine the operator runs whenever ANY hardware in the rack has been touched. Document this in the maintenance runbook.
- Add a "last calibrated" date prominently in service mode — if it's >90 days old, prompt for re-calibration.
- Build a passive "channel integrity" check that runs at startup: brief inaudible-amplitude check tone (-60 dBFS, 100 ms) on each channel through the system, listening on a sink-tap loopback for the expected signal — won't detect transducer-level miswiring but will detect software-side channel-map drift (Pitfall 3 vector).
- Service-mode "audio-interface re-calibration" workflow that walks the technician through wiring verification.

**Warning signs:**
The bed "feels off" without any other change. Operator reports inconsistent zone behavior. Maintenance occurred without a follow-up calibration.

**Phase to address:** Phase 4 (Meters + operator UI) for the calibration tooling; Phase 6 (Presets) for the recurring-prompt logic.

---

### Pitfall 18: Sleep / wake breaks the audio engine and the app doesn't recover

**What goes wrong:**
The Mac mini goes to sleep overnight (or briefly on a power glitch). On wake, the audio engine doesn't restart — the MOTU is connected, the app appears normal, but `engine.start()` fails silently or the engine is in a `paused` state with no clear way back. The operator has to quit and reopen the app (which they can't easily do because the kiosk is locked down).

**Why it happens:**
Core Audio HAL devices undergo a complex state transition on system sleep/wake. AVAudioEngine receives `AVAudioEngineConfigurationChangeNotification` but may not auto-restart on its own. USB devices may appear before macOS's audio subsystem has fully re-initialized them, so a re-start attempt at wake-time can fail.

**How to avoid:**
- Disable system sleep entirely on the kiosk Mac (`pmset -a sleep 0`) — the Mac runs 24/7, no sleep, only display sleep is acceptable.
- Subscribe to `NSWorkspace.didWakeNotification` and aggressively re-initialize the audio engine on wake: stop, wait 2 seconds for HAL to settle, restart, verify with a sentinel test buffer.
- Subscribe to audio engine configuration change notifications and treat any failure to restart as a watchdog-level event (R5 in FEATURES.md): try once more after a delay, if it still fails, restart the entire app via LaunchAgent.
- Phase 8 stress test: deliberately put the Mac to sleep mid-playback (close the lid if it has one, or `pmset sleepnow` from terminal), wake it, verify audio resumes within 3 seconds.

**Warning signs:**
Audio doesn't resume after a system event. Logs show wake notifications without subsequent successful engine restart. Operator reports app is running but bed is silent.

**Phase to address:** Phase 0 (Kiosk shell) for sleep-disable; Phase 2 (Capture) and Phase 3 (DSP) for restart logic; Phase 8 for stress testing.

---

### Pitfall 19: Notification / system dialog appears over the kiosk during a session

**What goes wrong:**
Mid-session, a macOS system notification appears: "iCloud is having trouble syncing," or "Backup failed," or "Headphones connected." The notification banner appears over the kiosk UI, visible to the operator AND to any guest who happens to glance up. The spell breaks.

**Why it happens:**
Default macOS allows any system process to display notifications. Even with Do Not Disturb on, certain "critical" notifications can override (low battery, software update, account warnings). Bluetooth device connections produce overlay notifications by default.

**How to avoid:**
- Strip the kiosk macOS user account: no Apple ID, no iCloud account, no Calendar account, no Mail, no Bluetooth devices paired (R3 in FEATURES.md).
- Set Focus to Do Not Disturb permanently with "allow no one" and "no apps."
- Disable notification center entirely if possible (`defaults write com.apple.notificationcenterui` flags to disable).
- The kiosk window collection behavior should include `.canJoinAllSpaces` and `.fullScreenPrimary` so the kiosk is always on top of incidental UI.
- Phase 0 install gate: leave the kiosk running for 24 hours with deliberate notification triggers (low disk space simulation, unplug power, plug Bluetooth keyboard) and verify nothing surfaces over the UI.

**Warning signs:**
Operator reports any non-app UI element appearing on screen. macOS notification logs show delivered notifications during session hours.

**Phase to address:** Phase 0 (Kiosk shell) — notification suppression is core to "kiosk."

---

### Pitfall 20: Building UI before the audio works — sunk-cost trap

**What goes wrong:**
Three weeks of beautiful SwiftUI work later, the operator UI looks gorgeous. Then we plug in the audio interface and discover that the channel-mapping API doesn't behave the way we assumed. The audio architecture needs significant rework. Now the UI has to be re-bound to a different model, the ViewModels need restructuring, and the prototype-quality SwiftUI is suddenly load-bearing.

**Why it happens:**
SwiftUI is fun and visible; AVAudioEngine + Core Audio HAL is invisible plumbing with grumpy edge cases. Natural temptation to do the visible thing first. The roadmap order (Phase 0 → 1 → 2 → 3 → 4 → ...) puts UI in Phase 4 deliberately, but the temptation to "just sketch the UI" early is strong.

**How to avoid:**
- Strict adherence to the phase order: Phase 1 (5-channel out) is just `print()` and a CLI test tone. Phase 2 (capture) is meters in a debug overlay. Phase 3 (DSP) is meters in a debug overlay with band-filtered output. Phase 4 is the FIRST phase where SwiftUI gets serious craft.
- Throwaway debug UI in Phase 1–3 — make it ugly on purpose so we don't get attached.
- Audio-engine API surface is contractually defined by Phase 3's end. Phase 4 builds against that contract. If the contract changes after Phase 4 starts, the UI must adapt — but the contract is the source of truth.
- Resist the urge to build the prototype's octagon UI in SwiftUI before Phase 4. Use the prototype's existing HTML for stakeholder demos in the meantime.

**Warning signs:**
SwiftUI work happening in Phase 0–3 beyond minimal debug surfaces. The team showing off UI screenshots when the audio engine doesn't yet output 5 channels.

**Phase to address:** Phase 0 — discipline must be set at project start; revisit at Phase 1, 2, 3 transitions.

---

### Pitfall 21: Premature stem separation work eats the schedule

**What goes wrong:**
Mid-Phase 3, someone (founder, contributor, the author themselves) starts experimenting with htdemucs / Spleeter / open-source stem separation models — "it would be so cool if v1 had real stems." Two weeks vanish. The model latency is 4–6 seconds, real-time is impossible, and v1 still doesn't have band-split working solidly. Schedule slips, motivation dips.

**Why it happens:**
Stem separation is genuinely cool. The math is fun. The demos online look magical. But PROJECT.md and STACK.md both already analyzed this — it's a v2 feature with rolling lookahead + crossfade, opportunistic background processing, not a v1 path.

**How to avoid:**
- Re-read PROJECT.md and the "out of scope" section before starting any spike.
- Code search for any references to `demucs`, `spleeter`, `stem` in v1 work — should be zero.
- If the cool-demo temptation strikes, channel it into the visualizer (D1) instead, which is also cool and IS in v1 scope.
- Document a "v2 ideas" file where stem separation, iPad remote, and other deferred items live — capture the energy without spending it now.

**Warning signs:**
Branch names containing `stem`, `demucs`, or `ml`. Conversation pivoting to "what if we just tried..." Time tracked on something not on the phase plan.

**Phase to address:** Phase 0 — set the discipline. Re-read at every phase transition.

---

### Pitfall 22: Operator UI assumes mouse — touch gesture failures break the workflow

**What goes wrong:**
The UI works flawlessly in dev with a trackpad. On the actual touch monitor at the venue, the small mute buttons are hard to hit, the meters' "long press to solo" gesture conflicts with macOS's touch behavior (or doesn't exist), and the operator double-tries every action. Sessions feel clumsy.

**Why it happens:**
SwiftUI on macOS treats touch as mouse events. Apple's guidance is "design for touch on iPad/iOS, mouse on macOS." We're doing the unusual thing: touch on macOS. Touch-target sizing differs (44 pt minimum on iOS HIG, smaller default on macOS), gesture vocabulary differs, and SwiftUI doesn't expose the same touch APIs on macOS as on iOS.

**How to avoke (sic) avoid:**
- Touch targets minimum 44×44 pt, ideally 56×56 pt for primary controls (faders, mute buttons).
- Test on the ACTUAL touch monitor as early as possible — Phase 0, before any real UI work — verify basic SwiftUI gestures (tap, drag) feel responsive.
- Drop to AppKit's `NSEvent` for the primary fader controls if SwiftUI's `Slider` feels laggy on the touch monitor (already flagged in STACK.md).
- Spacing and dead zones: the operator's hand will rest on the screen edge. Place no controls within 20 pt of any screen edge.
- Avoid hover-only affordances (no tooltips that only appear on hover; the touch monitor has no hover).

**Warning signs:**
Operator hits the wrong control. Operator double-taps because the first tap "didn't register." Faders feel laggy or "stuck."

**Phase to address:** Phase 0 — touch monitor in hand for early gesture validation; Phase 4 — full UI craft.

---

### Pitfall 23: Visualizer crash takes down the audio engine (or vice versa)

**What goes wrong:**
The visualizer process (Three.js in a webview, or a separate Metal app) crashes or freezes — animation glitch, GPU driver issue, whatever. If the audio engine and visualizer share a process, the audio thread now has a corrupt neighbor; OSC sends back-pressure into the audio thread; eventually the bed glitches or goes silent. Or: the audio app crashes and takes the visualizer down with it; the guest-facing screen goes black, drawing every eye in the room.

**Why it happens:**
Coupling audio and visuals in the same process means a crash in either kills both. Even without a crash, GPU work in the same process steals CPU from the audio thread. WebKit in particular is notorious for memory pressure and intermittent stalls.

**How to avoid:**
- The visualizer is a SEPARATE PROCESS communicating over OSC (already specified in FEATURES.md and STACK.md).
- The audio engine emits OSC bundles to `localhost:9000` at ~60 Hz. If nothing's listening, the OSC sends are still cheap (UDP, no back-pressure).
- The visualizer subscribes; if it crashes, the audio app doesn't know or care. LaunchAgent restarts the visualizer.
- The visualizer must be designed so that "no OSC for >2 s" produces a calm baseline (slow ambient pulse), not a black screen — so a brief disconnect is invisible to guests.
- Phase 8 stress test: kill the visualizer process during a session, confirm audio is unaffected and visualizer respawns within 3 seconds with a graceful re-entry.

**Warning signs:**
Audio glitches correlated with visualizer activity. Visualizer freeze takes audio down. Black screen for guests during a session.

**Phase to address:** Phase 7 (OSC + visualizer) — process boundary is architectural; verify in Phase 8.

---

### Pitfall 24: Logs fill the disk and the system runs out of space

**What goes wrong:**
After six months of sessions, the kiosk Mac fills its disk with logs. macOS responds in surprising ways at low disk space — TCC behavior changes, the audio engine fails to allocate buffers, the app may not launch. The bed silently degrades.

**Why it happens:**
Without rolling retention, swift-log to a file backend will append forever. A busy log line per audio buffer (which is tempting for debugging) at 48 kHz / 256 samples = 187 lines/sec = 16 million lines/day = gigabytes/week.

**How to avoid:**
- Rolling log retention: keep last 7 days of operator-facing events, last 30 days of error events, rotate every 100 MB.
- Implement disk-space monitoring in service mode: warn if free disk <5 GB, alert if <1 GB.
- Never log per-buffer events at INFO level — rate-limit anything in the audio path to once per second maximum, and only at DEBUG level (off by default in production).
- Periodic log-export reminder in service mode: "logs older than 30 days will rotate; export if you need history."

**Warning signs:**
`df -h` shows kiosk disk filling. `ls -lah /var/log/SoundTemple` (or wherever) shows multi-GB log files. Random app failures after long uptime.

**Phase to address:** Phase 8 (Hardening) — rolling logs are a hardening concern; basic file logging in earlier phases is fine.

---

### Pitfall 25: First-show jitters — too much reliance on "I tested at home"

**What goes wrong:**
Opening night at The School. The bed sounds different in the venue than in the dev workshop: room acoustics differ, the venue's ground/AC differs, the actual transducers behave differently mounted in the actual bed than they did on the bench. The operator (also nervous) has never run a real session before. Multiple things go wrong, the team scrambles, the experience suffers.

**Why it happens:**
The bed is a physical object in a physical room. Every variable that can differ between dev and prod — does. Software-only testing cannot reveal mechanical, acoustic, electrical, or human-factors issues that only appear in situ.

**How to avoid:**
- Schedule a "soft launch" session before the public open: invite eight friends-of-the-team, run a real session with the real operator, collect feedback. Do this AT LEAST a week before the public opening.
- Operator does at least three full session rehearsals at the venue before any guest is invited.
- Phase 8 hardening explicitly includes a 4-hour continuous play test at the venue with the actual hardware in the actual rack at the actual room temperature.
- An installer (or the developer) is on-site for the first three real sessions to catch and fix any field issues before they become recurring problems.
- Post-each-of-first-10-sessions debrief with the operator: what felt off, what worked, what they wish they could do.

**Warning signs:**
Schedule pressure pushing the soft launch out. Operator has never run a real session. The team has never seen all five transducers running simultaneously at venue volume in venue conditions.

**Phase to address:** Phase 8 (Hardening) — explicit "venue rehearsal" gate before the public open.

---

## Technical Debt Patterns

Shortcuts that seem reasonable but create long-term problems for *this* product.

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| Use `Array<Float>` in render block instead of `UnsafeMutableBufferPointer` | Idiomatic Swift, less unsafe code | Allocations on the audio thread = glitches under load (Pitfall 5). Hard to find later. | Never in production. Acceptable in a one-off DSP exploration script that never runs in a render block. |
| Hard-code MOTU device by name string instead of UID | Faster to wire up | Two MOTUs in the same network/USB hub will collide; replacing the unit with another of the same model breaks the install (Pitfall 3) | Acceptable in Phase 1 spike code; must be UID-based by Phase 4. |
| Use `print()` or `os_log` from inside an audio render block for "just one debug line" | Visible debugging | Locks acquired on the audio thread = the next glitch hunt (Pitfall 5) | Never. Use a lock-free queue + draining worker thread. |
| Skip the band-split crossover phase verification because "LR4 is phase-coherent by design" | Saves a calibration step | Phase cancellation between feet/root produces a dead zone in the bed (Pitfall 7) | Never; verify in Phase 5 with measurement. |
| Hard-code the frequency-band crossover points in the band-split code | Faster than building config | Different transducer batches may want different splits; service-mode adjustability is needed for a permanent install | Acceptable through Phase 5; expose as service-mode config by Phase 8. |
| Do a full Apple Developer ID + notarization pipeline only at Phase 8 ("we'll do it at the end") | Feels like premature DevOps | Notarization issues block the install — "I can't open this app from an unidentified developer" is a Friday-night-emergency scenario | Acceptable only if Phase 0 includes a single notarized build to prove the pipeline works. Don't leave the entire pipeline for the last week. |
| Skip the pre-session contraindications card "because the operator will just say it verbally" | Less UI to build | Operator forgets, or the venue swaps staff, or someone with a pacemaker is on the bed and nobody asked. Audit trail (D16) is also lost. | Never. Build it (S5 in FEATURES.md). |
| Run macOS auto-update during the build phase ("we'll lock it down at install") | Stay current with security patches | Risk of building against a macOS that's no longer the deploy target; risk of an OS-level surprise during install week. | Acceptable until Phase 0 install dry-run; then pin macOS for the entire duration of the project. |
| Allow the kiosk user to be admin "for convenience during install" | Easier to install software during the build | Operator running as admin can accept an OS update prompt or system change that breaks the install | Acceptable only on a separate admin user (which is how it should be set up from Phase 0). Kiosk user is non-admin from day one. |
| Use the same MacBook for dev and as the deployment Mac mini | Saves buying a Mac mini early | Subtle differences (Apple silicon variants, memory, thermal envelope, USB chipset) reveal themselves only in the venue. The deployment Mac is the source of truth. | Acceptable through Phase 3 if the deployment Mac mini is acquired by Phase 4; never acceptable past Phase 5. |

---

## Integration Gotchas

Common mistakes when connecting to external services and hardware.

| Integration | Common Mistake | Correct Approach |
|-------------|----------------|------------------|
| **ScreenCaptureKit + Spotify** | Assume Spotify always plays — sometimes Spotify pauses on its own (network blip, ad break, premium expiry). The bed plays silence. | Surface "captured stream is silent for >5 s while no UI pause" as an operator banner: "Source appears to be paused or silent. Check Spotify." |
| **ScreenCaptureKit + browser tabs** | Capture the browser process at the system level — works for the *audible* tab, doesn't distinguish tabs. Operator opens email in another tab; nothing changes for capture (good). Operator opens a YouTube tab while another YouTube tab is the source — both mix into the capture (bad). | Document for operator: "only one audio source at a time." UI shows the post-capture spectrum so operator can see if something unexpected is in the mix. |
| **MOTU driver vs class-compliant fallback** | Assume the MOTU driver is always present. After a macOS update, the driver may be disabled until the user re-grants security permission for it. The MOTU still works (class-compliant fallback) but only at 2-channel stereo, not multi-channel. | Detect device capability mismatch at startup: if MOTU appears as 2-channel only, surface a service-mode banner "MOTU driver requires re-authorization in System Settings → Privacy & Security." |
| **MediaRemote framework (for D7 now-playing)** | Use the private `MediaRemote.framework` — works today, will likely be locked down in a future macOS as Apple has been restricting private framework access. App may stop showing "now playing" after an OS update. | Treat MediaRemote as best-effort, optional. The product must work without it. Consider AppleScript bridge to Spotify/Music as alternative. Wrap in feature flag — disable if it errors. |
| **AVAudioEngine + AVAudioConverter sample-rate** | Assume the converter handles all rate changes transparently. It does for steady-state, but when the input format changes mid-stream (e.g., source app changes sample rate), the converter must be torn down and rebuilt — a naive pipeline produces glitches at the change. | Subscribe to format-change events; on any change, pause the engine, rebuild the converter, resume. |
| **OSCKit + visualizer** | Send OSC bundles synchronously from the audio thread — UDP send blocks for tens of microseconds occasionally, that's enough to glitch a 256-sample buffer. | OSC sends happen on a dedicated background thread, fed by the audio thread via lock-free queue. |
| **LaunchAgent + macOS sandboxing** | Combine `KeepAlive` with `App Sandbox = true`. Sandbox restricts what KeepAlive can do, and crash-restart can fail. | Don't sandbox the v1 app (already in STACK.md). Developer ID + notarization, no sandbox. |
| **Apple Developer ID notarization** | Submit a build with debug code or unstripped symbols — notarization may fail, or worse, succeed with a warning the developer ignores. The warning catches up at install time. | Build a CI step that submits to notarization on every release candidate, treats any warning as fatal. |
| **Touch monitor over USB-C** | Assume the monitor's USB-C uplink will charge the Mac mini. Some configurations don't, leading to a powered-off Mac mini overnight. | Use a separate power cable for the Mac mini (not relying on touch-monitor USB-C power delivery). |

---

## Performance Traps

Patterns that work in dev but fail in production conditions.

| Trap | Symptoms | Prevention | When It Breaks |
|------|----------|------------|----------------|
| **Per-buffer Swift `print()` for "just temporary debugging"** | Intermittent audio clicks, especially when log output is redirected to a slow tty or piped to a console viewer | Lock-free queue + drain on background thread; rate-limit logs from audio path | First long session where the dev machine doesn't have the Console app open to consume logs |
| **`AVAudioPCMBuffer` allocated per render call instead of reused** | Audio thread shows allocation in Instruments; periodic glitches under CPU load | Pre-allocate one buffer at engine startup, reuse via pointer arithmetic | Under any concurrent CPU load (UI animation, log rotation, background process) |
| **SwiftUI `@Published` updates from the audio thread for meters** | Crash, or main-thread meter updates lag and become non-monotonic | Audio thread writes to atomic Float; UI reads on a 60 Hz timer (Combine throttle) | Immediately, every time |
| **OSC sends every audio buffer (~5.3 ms)** | Visualizer is over-driven; UDP packets dropped; audio thread spends time on send | Aggregate to ~60 Hz (every ~16 ms) on a background queue | Visualizer hardware that's not high-end; busy network |
| **No backpressure on the lock-free ring buffer between audio and UI** | Memory grows over a long session; eventual OOM | Single-producer-single-consumer ring with fixed capacity; drop newest if reader is behind | After hours of session time |
| **FFT size choice that's not a power of 2** | vDSP performs slow path; 30% extra CPU | Use 1024 or 2048-sample FFT (power of 2); zero-pad input as needed | At any sustained CPU load |
| **CoreAudio device probe (`AudioObjectGetPropertyData`) called on the audio thread** | Sporadic glitches on device change, no obvious cause | All HAL queries on a background queue; cache device info; subscribe to change notifications | When the audio interface is unplugged or reconfigured |
| **Synchronous file write of preset save during a session** | UI hitch when saving a preset mid-session; audio glitch if save happens during an active session | Save async on a background queue; never block the main thread for I/O | Whenever the operator saves a preset live |
| **Allocating a new `AVAudioConverter` on every buffer** | High CPU, intermittent glitches | One converter, created at engine start, reused | Immediately under load |
| **Holding a strong reference to `self` in render blocks** | Reference cycles, retain count growth, eventual leak | Use `[unowned self]` or capture only the C buffer pointers needed | Slowly over hours of use |

---

## Security Mistakes

Domain-specific security and privacy issues for a venue installation.

| Mistake | Risk | Prevention |
|---------|------|------------|
| **Microphone access requested but not used** | Triggers TCC prompt unnecessarily; unattended boot blocked; user/staff confused why the bed wants the mic | Request ONLY ScreenCaptureKit + audio-output entitlements. Do NOT request microphone unless we actually use it (we don't). |
| **OSC port open to the local network instead of localhost** | Anyone on the venue WiFi can send OSC commands to the visualizer (or the audio engine if we expose OSC inputs in v2). Could cause visual glitches or worse. | Bind OSC sockets to `127.0.0.1` only, never `0.0.0.0`. Document in STACK.md. |
| **Kiosk Mac on the venue's main WiFi network with file sharing on** | Venue staff or guests could discover/connect to the kiosk's shared folders | Disable all sharing services on the kiosk Mac (System Settings → General → Sharing → all OFF). Disable Bonjour. Connect to a separate VLAN if any network access is needed. |
| **App writes preset files to a world-writable location** | Another process or user could corrupt presets | Write to `~/Library/Application Support/SoundTemple/` (user-only readable) with explicit permissions check on startup. |
| **Service-mode PIN hard-coded in the app** | Anyone with a copy of the .app can extract the PIN | Store PIN hash in the keychain or in a venue-specific config file outside the bundle; allow PIN change on install. |
| **Logs contain PII** (e.g., session metadata with guest names if anyone enters them) | Logs are read by support; PII handling becomes a concern | Don't ask for guest names. If session names ever include personal info, strip from logs. |
| **macOS user account is also an iCloud account** | iCloud sync of presets, screenshots of the kiosk, calendar reminders surfacing on screen | Kiosk user is local-only, no iCloud, no Apple ID (R3 in FEATURES.md). |
| **App bundle is unsigned or expired Developer ID** | macOS Gatekeeper blocks launch on the deployment Mac; install becomes blocked | Maintain Developer ID certificate, monitor expiry, notarize every release. |
| **No physical lock on the Mac mini in the rack** | Theft. Or a curious guest unscrews the cabinet, plugs in a USB drive, etc. | Lock the rack. Fill unused USB-C ports with port blockers (cheap, prevents accidental device insertion). |
| **MOTU's onboard DSP loopback enabled without thinking** | Captured audio could be looped back to outputs creating a feedback loop | Verify MOTU's onboard mixer is set to a known-good state on install (no hidden routing). Document. |

---

## UX Pitfalls

Operator-facing experience mistakes specific to this product.

| Pitfall | User Impact | Better Approach |
|---------|-------------|-----------------|
| **Treating the operator as a sound engineer** | Operator gets EQ knobs, gain stages, attack/release sliders — gets lost, makes worse decisions than the defaults | Body-zone language only; never expose Hz, dB, attack/release. Operator vocabulary = head/heart/belly/root/feet, profile name, master, mute. |
| **Showing system-level information (CPU, memory, network) to the operator** | Operator becomes a sysadmin, panics over normal fluctuations | Operator UI shows ONLY operator-relevant state. System health lives in service mode (D15). |
| **Modal dialogs that pause the bed** | Bed goes silent mid-session for a "are you sure?" prompt | Confirmations must be in-line and non-blocking, OR explicitly designed for "between sessions" moments. Never block audio mid-session. |
| **Silent failures** | Operator doesn't know the capture is silent; the bed plays nothing; the operator is confused | Every failure mode has an operator-readable banner. "Source is silent." "MOTU disconnected." Never just stop. |
| **Inconsistent gesture vocabulary across the UI** | Operator learns "tap to mute" in one place, "long-press to mute" elsewhere; muscle memory breaks | One gesture per action, applied consistently. Tap = primary action. Long-press = secondary (e.g., audition the mute). Drag = continuous (faders). |
| **Rapid-blink or strobing visuals** | Photosensitive guests at risk; even without medical issue, strobing breaks the contemplative mood | All visual transitions are slow (300+ ms) and continuous. Visualizer (D1) is explicitly designed slow and ambient. |
| **Text too small for the operator to read across the room** | Operator must be at the touch monitor to read — defeats "glance from across the room" use cases | Active state header (preset name, profile, time elapsed) at large size, high-contrast. 20+ pt minimum for important text. |
| **Inconsistent terminology between audience profile and arc preset names** | Operator confuses "Sensitive profile" with "Sensitive arc" — they overlap but are different concepts | Visually distinguish: profile is the audience type (one of three), arc is the time-curve preset (one of three). Same names + clear visual hierarchy is fine; ambiguous naming is not. |
| **Calibration mode buried in settings** | Operator can't find it after the install team leaves; bed wiring concerns become a service call | Calibration is one tap from the operator's main screen — not buried. The PIN gate is on changes that affect runtime, not on running a calibration check. |
| **No "I made a mistake" affordance** | Operator loads the wrong preset, can't undo; mid-session changes are scary | "Revert to last preset" is one tap. Mid-session profile change has a 3-second undo window. |
| **Notification of completed action only on screen, never auditory** | Operator looking at the bed (not the screen) misses confirmations | A subtle visual change is fine; a sound would break the room. Optional: very brief haptic on the touch monitor if hardware supports it (most don't). |
| **Operator UI uses different timing than the running session** | Operator sees "5 minutes elapsed" but the session arc says "Build segment, ~3 min in" — confusing | One clock, one source of truth. The session timer (T15) and the arc position (D9) read from the same elapsed-time variable. |

---

## "Looks Done But Isn't" Checklist

Things that appear complete in dev but are missing critical pieces for a venue install.

- [ ] **Audio capture works:** Tested with Spotify only — verify YouTube, local files, AND a known-DRM source (Apple Music protected track) so the operator UI banner case is exercised (Pitfall 1)
- [ ] **5-channel routing works:** Tested at engine startup — verify channel map persists after USB unplug/replug, after sleep/wake, after macOS upgrade (Pitfalls 3, 4, 18)
- [ ] **Limiter engaged:** Verified peak limiting — also verify RMS limiter at the Sensitive ceiling AND that the visible ceiling line on the meter (D11) actually corresponds to the active limiter (Pitfalls 8, 9)
- [ ] **Kiosk mode works:** UI is full-screen — verify NO notifications can appear over it (low-disk warning, software-update prompt, calendar alert) over a deliberate 24-hour stress (Pitfall 19)
- [ ] **Boot to app:** Comes back after power cycle — verify under five different shutdown causes: power yank, normal shutdown, kernel panic simulation (`sudo dtrace -w -n 'BEGIN{ panic(); }'` on a non-prod machine!), update reboot, sleep/wake (Pitfalls 11, 18)
- [ ] **Calibration works:** Each channel produces sound on its zone — verify per-channel polarity is testable AND correctable (Pitfall 7)
- [ ] **Presets save/load:** Saves work in dev — verify atomic writes survive a power cut mid-save (kill -9 the process during a save, verify the preset file is intact or reverts to previous)
- [ ] **Visualizer runs:** Renders nicely — verify it survives the audio engine going down AND the audio engine survives the visualizer going down (Pitfall 23)
- [ ] **OSC delivery:** Visualizer reacts — verify with the OSC port firewalled (visualizer should keep showing baseline, audio should be unaffected) (Pitfall 23)
- [ ] **Logs work:** Files exist — verify rolling retention actually rotates (run a script that logs aggressively for an hour, check disk usage stays bounded) (Pitfall 24)
- [ ] **Audience profiles:** All three load — verify the Sensitive profile's actual measured SPL at the bed is meaningfully lower than Standard (Pitfall 9)
- [ ] **Service mode:** PIN works — verify operator cannot accidentally enter service mode by gesture chaos; verify quitting from service mode actually returns to the operator UI (not a black screen)
- [ ] **Contraindications card:** Card appears — verify the operator cannot start audio without dismissing it AND verify the dismissal is logged (D16)
- [ ] **Display sleep:** Disabled — verify the screen is on after 1 hour of operator inactivity (Pitfall 13)
- [ ] **Software update:** Disabled — verify by checking Settings AND by trying to manually trigger an update as the kiosk user (should be denied) (Pitfall 11)
- [ ] **Notarization:** App is signed — verify the signed `.app` opens cleanly on a freshly-installed macOS via right-click → Open without "developer cannot be verified" warning
- [ ] **Operator runbook:** Document exists — verify by handing it to someone who has never seen the system and watching them set up a session (target <15 minutes per PROJECT.md)
- [ ] **Hum check:** No audible hum at idle — verify with the venue's actual AC, all amps powered on, master at 0% (Pitfall 14)
- [ ] **Heat check:** Mac mini fits in the rack — verify chip temperature stays <85°C after 4 hours of continuous playback in the actual rack (Pitfall 12)
- [ ] **Sample-rate correctness:** Pitch is correct — verify a known 440 Hz reference plays at 440 Hz at the transducer, not 432 Hz or 480 Hz (Pitfall 6)

---

## Recovery Strategies

When pitfalls occur despite prevention, how to recover.

| Pitfall | Recovery Cost | Recovery Steps |
|---------|---------------|----------------|
| Bed plays silence on Apple Music (Pitfall 1) | LOW | Operator switches source to Spotify or local file; UI banner explains the cause |
| TCC permission lost after OS event (Pitfall 2) | MEDIUM | Service mode → "Re-grant Screen Recording" walks installer through System Settings; if no installer on-site, app shows QR code with instructions for calling support |
| Channel map drifted after USB event (Pitfall 3) | LOW | Service mode → "Re-verify channels" runs the calibration sequence and re-applies the channel map; takes ~2 min |
| Audio fell back to wrong device (Pitfall 4) | LOW | Operator hits panic-stop (T16); service mode shows "MOTU not detected"; reconnect cable, re-verify channels |
| Audio thread glitches under load (Pitfall 5) | HIGH | Cannot recover at runtime — requires code fix and redeploy. Mitigation: panic-stop and switch to a backup playback mode (just play the source through built-in stereo to a stand-by speaker) until fix lands |
| Pitch shift / drift (Pitfall 6) | MEDIUM | Service mode → "Reset audio engine" rebuilds converters; if persistent, lock MOTU rate to 48 kHz in Audio MIDI Setup |
| Phase cancellation in low end (Pitfall 7) | MEDIUM | Service mode → polarity flip on one of the affected channels; rerun calibration measurement |
| Transducer damaged from over-driving (Pitfall 8) | HIGH | Replace transducer ($50–200 + service trip); update RMS limiter ceiling so it can't recur; document the song that caused it |
| Guest reports nausea (Pitfall 9) | HIGH | Operator panic-stop, calmly help guest sit up, water, room lighting up, follow runbook; investigate session log to identify exposure pattern; consider lowering Sensitive ceiling further |
| Operator confused about a song (Pitfall 10) | LOW | Operator falls back to known-working preset OR skips song; UI improvements in next release |
| OS auto-updated overnight (Pitfall 11) | MEDIUM | Verify ScreenCaptureKit still works on the new OS; if broken, restore from Time Machine to the pinned macOS revision; lock down auto-update again |
| Mac mini overheating (Pitfall 12) | MEDIUM | Add ventilation to the rack (drill vent holes, add a quiet fan); verify temps drop |
| Display blank, won't wake (Pitfall 13) | LOW | Hidden keyboard in service-access drawer; press any key to wake; fix display-sleep settings in service mode |
| Ground loop hum (Pitfall 14) | MEDIUM | Move all gear to a single circuit; insert ground-lift DI boxes if needed; in worst case, an electrician installs a dedicated isolated circuit |
| HVAC masking → over-pushed bed (Pitfall 15) | LOW | Operator training: trust the limiter ceiling; HVAC-off recommendation in venue runbook |
| Wrong preset loaded (Pitfall 16) | LOW | Operator hits "revert" or switches profile; in-session change is acceptable for this case |
| Calibration drift undetected (Pitfall 17) | LOW | Re-run calibration mode; takes 60 seconds |
| Sleep/wake broke audio (Pitfall 18) | LOW | LaunchAgent restart-on-crash should auto-recover; if not, service mode → "Restart audio engine" |
| Notification appeared during session (Pitfall 19) | LOW | Identify and disable the source (kiosk user account hardening); apologize to operator |
| Built UI before audio worked (Pitfall 20) | HIGH | Pause UI work, complete the audio-engine contract, refactor UI to match. Costly but recoverable. |
| Stem separation rabbit hole (Pitfall 21) | MEDIUM | Stop the spike, document findings for v2, return to phase plan. Cost is the time spent. |
| Touch UX broken on real touch monitor (Pitfall 22) | MEDIUM | Increase touch targets, drop to NSEvent for primary controls; redo the layout with the actual monitor in hand |
| Visualizer brought down audio (or vice versa) (Pitfall 23) | MEDIUM | Refactor to separate processes if not already; cost depends on how coupled they were |
| Disk filled with logs (Pitfall 24) | LOW | Service mode → "Rotate logs now"; install rolling retention if not already in place |
| First-show jitters (Pitfall 25) | MEDIUM-HIGH | Reschedule public open if multiple issues; treat first sessions as friendly-audience rehearsals not paid shows |

---

## Pitfall-to-Phase Mapping

How roadmap phases should address these pitfalls. Each phase's success criteria should include verification steps for the pitfalls it owns.

| Pitfall | Prevention Phase | Verification |
|---------|------------------|--------------|
| 1 — DRM source captures silence | Phase 2 (Capture) | Test with Apple Music protected track; confirm operator banner appears |
| 2 — TCC permission blocks unattended boot | Phase 0 (Kiosk shell) | Boot self-check for Screen Recording permission; verified by `tccutil reset` then boot |
| 3 — Channel map drift on USB event | Phase 1 (5-ch out) | Re-set channel map on every config-change notification; verified by USB unplug-replug test |
| 4 — Auto-failover to wrong device | Phase 1 (5-ch out) | UID-pinned device; verified by yanking USB during playback |
| 5 — Render block runtime violation | Phase 3 (DSP) | Marked render blocks; Instruments Audio template clean; verified by torture test |
| 6 — Sample-rate mismatch | Phase 2 (Capture) | AVAudioConverter inserted; verified at 44.1, 48, 96 kHz MOTU settings |
| 7 — Phase cancellation low end | Phase 5 (Limiter + safety) | LR4 crossovers; per-channel polarity in calibration; verified by bed measurement |
| 8 — Over-driving transducers | Phase 5 (Limiter + safety) | HPF + LPF + peak/RMS limiter; verified by 60s-pink-noise stress test per channel |
| 9 — Vibroacoustic exposure exceeds therapeutic window | Phase 5 (Limiter + safety) + Phase 6 (Presets) | Conservative Sensitive ceilings; session-dose governor; contraindications card |
| 10 — Operator can't diagnose "off" song | Phase 4 (Operator UI) | Spectral display + per-zone source-RMS shown; verified by test sessions with three distinct songs |
| 11 — macOS auto-update reboots | Phase 0 (Kiosk shell) | Auto-update disabled; verified by Settings inspection and update-prompt test |
| 12 — Mac mini overheating | Phase 8 (Hardening) | Rack ventilation + 4-hour stress test in venue rack; chip temp logged |
| 13 — Display sleep blanks UI | Phase 0 (Kiosk shell) | IOPMAssertion in app; verified by 1-hour idle check |
| 14 — Ground loop hum | Phase 8 (Hardening) | Single-circuit install; verified by idle noise floor check at install |
| 15 — HVAC masking | Phase 4 (Operator UI) + Phase 5 (Limiter) | Visible ceiling line; SPL reference button; HVAC-off documented in runbook |
| 16 — Wrong preset loaded | Phase 6 (Presets) | Confirm-on-load sheet; persistent active-preset header; profile color coding |
| 17 — Calibration drift undetected | Phase 4 (Calibration tooling) + Phase 6 (Presets) | One-tap calibration accessible to operator; "last calibrated" age in service mode |
| 18 — Sleep/wake breaks audio | Phase 0 (Kiosk shell) + Phase 2 (Capture) | System sleep disabled; engine restart on wake notification; verified by sleepnow test |
| 19 — Notification over kiosk | Phase 0 (Kiosk shell) | DND on; iCloud/Mail/Calendar removed; 24-hour stress with deliberate triggers |
| 20 — UI before audio (sunk cost) | Phase 0 — discipline | Phase order strictly followed; debug UI only through Phase 3 |
| 21 — Premature stem separation | Phase 0 — discipline | Code-search for "demucs"/"spleeter"/"stem" returns zero results in v1 work |
| 22 — Touch UX assumes mouse | Phase 0 (Kiosk shell) for early validation; Phase 4 (Operator UI) for full craft | Touch monitor in hand from Phase 0; gesture test scripts run in Phase 4 |
| 23 — Visualizer crash takes down audio | Phase 7 (OSC + visualizer) | Separate process; verified by killing each process during a session |
| 24 — Logs fill disk | Phase 8 (Hardening) | Rolling retention + disk-space monitoring; verified by aggressive-log stress test |
| 25 — First-show jitters | Phase 8 (Hardening) | Soft-launch sessions before public open; on-site installer for first three real sessions |

---

## Sources

- [Apple — ScreenCaptureKit documentation](https://developer.apple.com/documentation/screencapturekit/) — capture API surface, audio output type behavior — **HIGH**
- [Apple — Privacy access for Screen Recording (TCC)](https://support.apple.com/guide/mac-help/control-access-to-screen-recording-on-mac-mchld6aa7d23/mac) — TCC behavior, prompts, reset — **HIGH**
- [Tasty Pixel — Four Common Mistakes in Audio Development (Michael Tyson)](https://atastypixel.com/four-common-mistakes-in-audio-development/) — canonical real-time audio thread rules; basis for Pitfall 5 — **HIGH**
- [Apple — AVAudioEngine documentation](https://developer.apple.com/documentation/avfaudio/avaudioengine) — configuration change notifications, device handling — **HIGH**
- [Apple Developer Forums — AVAudioEngine and Multiroute / channel mapping](https://developer.apple.com/forums/thread/15416) — channel-map persistence patterns — **MEDIUM**
- [Apple Developer Forums — ScreenCaptureKit `-3805` regression on macOS 15](https://developer.apple.com/forums/) — confirmed Pitfall 2 vector — **MEDIUM**
- [Dayton Audio BST-1 transducer datasheet](https://www.daytonaudio.com/) — power handling, frequency response, mounting — **HIGH** (basis for Pitfall 8)
- [Whole-body vibration safety — Wikipedia](https://en.wikipedia.org/wiki/Whole-body_vibration) — 4–8 Hz vestibular coupling — **MEDIUM** (basis for Pitfall 9)
- [Frequency-dependent effects of vibration on physiological systems — PMC](https://pmc.ncbi.nlm.nih.gov/articles/PMC4694567/) — therapeutic window for vibroacoustic — **MEDIUM**
- [OSHA — Occupational Noise Exposure](https://www.osha.gov/noise) — 85 dBA exposure baseline — **HIGH**
- [Vibroacoustic therapy contraindications — multiple sources](https://great-awakening.org/cautions-to-vibroacoustic-therapy-guidelines/) — pacemaker, pregnancy, epilepsy, etc. — **MEDIUM**
- [Sound on Sound — Pink noise calibration](https://www.soundonsound.com/techniques/mixing-pink-noise-reference) — install calibration practice — **HIGH**
- [Sound on Sound — Loudspeaker placement and bass nodes](https://www.soundonsound.com/sound-advice/q-help-room-modes) — coupled-source phase cancellation — **HIGH** (basis for Pitfall 7)
- [Apple — `IOPMAssertion` documentation](https://developer.apple.com/documentation/iokit/iopmlib_h) — display-sleep prevention — **HIGH**
- [Apple — `pmset` man page](https://developer.apple.com/library/archive/documentation/Darwin/Reference/ManPages/man1/pmset.1.html) — sleep settings on macOS — **HIGH**
- [Linkwitz-Riley crossover — Wikipedia](https://en.wikipedia.org/wiki/Linkwitz%E2%80%93Riley_filter) — phase coherence at crossover — **HIGH**
- [Hum, ground loops and audio — Sound on Sound](https://www.soundonsound.com/sound-advice/q-how-do-i-eliminate-mains-hum) — ground loop diagnosis — **HIGH** (basis for Pitfall 14)
- [Apple — App Sandbox and LaunchAgents notes](https://developer.apple.com/documentation/security/app_sandbox) — sandbox restrictions on KeepAlive — **HIGH**
- PROJECT.md, STACK.md, FEATURES.md, ARCHITECTURE.md — internal documents informing the product-specific framing of every pitfall — **HIGH**

---

*Pitfalls research for: SoundTemple — permanent macOS-native multi-channel haptic sound-bed installation*
*Researched: 2026-04-25*
