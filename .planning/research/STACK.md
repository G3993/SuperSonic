# Stack Research

**Domain:** Permanent macOS-native multi-channel audio kiosk (haptic sound-bed installation)
**Researched:** 2026-04-25
**Confidence:** HIGH for Apple frameworks and pro-audio hardware; MEDIUM for kiosk tooling specifics

> Platform decision (Swift / macOS native for v1, JUCE/C++ optional for v2) is upstream of this document and not re-evaluated. This file is prescriptive about which Apple frameworks and SwiftPM packages to use on day one.

---

## Minimum macOS Target — and Why

**Target: macOS 14.4 Sonoma minimum, build & ship on macOS 15 Sequoia.**

Rationale:
- ScreenCaptureKit system-audio capture is generally available from macOS 13 Ventura, but the early-13 implementation is buggy and was repeatedly patched through 13.x and 14.x. macOS 14.4+ is where audio-only `SCStream` configurations stabilized for long-running sessions.
- macOS 15 Sequoia exposes a proper recording-output API and microphone capture inside ScreenCaptureKit, AND it introduced a regression where `SCStreamErrorDomain Code=-3805` can fire on session start. The regression is patched in 15.1+. Pin to 15.1 or later for the deployment Mac.
- Apple silicon (M-series) Mac mini is the deployment hardware — Core Audio HAL latency on Apple silicon is meaningfully better than Intel, and Accelerate vDSP gets NEON acceleration for free.
- Single venue, single machine — there is no pressure to support old macOS for the customer base. Pin to a known-good macOS revision and freeze it for the install (do not auto-update).

Confidence: **HIGH** for the version floor; **MEDIUM** for the specific 15.x patch number — verify against current Apple release notes when provisioning the install machine.

---

## Recommended Stack

### Core Apple Frameworks (all built into macOS — no SwiftPM dependency)

| Framework | Min macOS | Purpose | Why Recommended |
|-----------|-----------|---------|-----------------|
| **ScreenCaptureKit** | 13.0 (use 14.4+) | System-audio loopback capture (Spotify / YouTube / Apple Music / browser / any process) | The ONLY first-party path to capturing arbitrary system audio without a kernel extension or virtual driver. `SCStreamConfiguration.capturesAudio = true` + `SCStreamOutputType.audio` delivers `CMSampleBuffer`s containing the system audio mix. Deprecates BlackHole/Soundflower for new code. |
| **AVFoundation / AVAudioEngine** | 10.15 | Audio graph: convert `CMSampleBuffer` → `AVAudioPCMBuffer`, drive bands, route to multi-channel output | High-level node graph that solves real-time scheduling, format conversion, mixing, and HAL output. Standard for Swift audio apps; covers ~95% of what we need without dropping to AudioToolbox. |
| **AVAudioSourceNode / AVAudioSinkNode** | 10.15 | Custom DSP nodes inside AVAudioEngine — sample-accurate band split, level metering | The escape hatches that make AVAudioEngine viable for non-trivial DSP. Source nodes inject custom-rendered audio (e.g., a band's filtered output); sink nodes tap a stream for analysis without affecting playback. Both run on the real-time audio thread. |
| **Accelerate / vDSP** | 10.0 (use current) | FFT, biquad filtering, RMS, peak detection — all DSP math | Apple's hand-tuned SIMD library. NEON/AMX-accelerated on Apple silicon. The right primitive for spectral routing — multi-band crossover via 4th-order Linkwitz-Riley biquads (vDSP_biquadm), or FFT-domain magnitude binning for the visualizer. Avoids rolling your own DSP and avoids C++ bindings. |
| **AudioToolbox / Core Audio HAL** | 10.0 | Channel-map setting on the engine output node, hardware format negotiation | AVAudioEngine alone cannot route node-N → physical-channel-M. You must reach through `engine.outputNode.auAudioUnit` and either set `channelMap` on the AU or set the HAL device's stream format directly. This is unavoidable for ≥3 output channels. |
| **CoreMIDI** | 10.0 | (Optional) Send MIDI from operator UI to external lighting / DAW for testing | Already in the prototype's design. Trivial to add for venue integrations later. |
| **SwiftUI** | 14.0 (use 15.0 features where helpful) | Operator UI on the touch monitor | Touch-first layout, animations, and dark-mode glass surfaces match the existing prototype's visual language out of the box. SwiftUI's NavigationStack + Observable macro give us a clean MVVM with minimal ceremony. Drop into AppKit only for specific gaps (see Hybrid Note below). |
| **AppKit (NSWindow, NSEvent, NSViewRepresentable)** | 10.0 | Window-level kiosk behavior, full-screen presentation, raw touch/event taps SwiftUI doesn't expose | Required for: kiosk window styling (`NSWindow.collectionBehavior = .fullScreenPrimary`, hide menu bar via presentationOptions), raw `NSEvent` for low-level touch latency tuning if needed, and a few `NSViewRepresentable` wrappers for things SwiftUI still does poorly (custom sliders with sub-pixel haptic feel, large meter views). |
| **Combine / async-await** | 13.0 | UI binding from the audio engine's level meters → SwiftUI views | Use `@Observable` (Swift 5.9+) for view models; debounce meter updates to ~60Hz with a Combine `throttle(for:scheduler:latest:)` so we never block the audio thread. |
| **SwiftData** | 14.0 | Persist named session presets locally | Modern, declarative, Codable-friendly. SQLite under the hood. Right size for tens-to-hundreds of presets on a single machine. See Persistence section for caveats vs. plain Codable+JSON. |

### Supporting SwiftPM Packages (small, focused, well-maintained)

| Package | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| **OSCKit** (orchetect/OSCKit) | 0.7.x or current main | OSC client for the visual companion display | Spec-compliant OSC 1.1, actively maintained, pure Swift, SwiftPM-native, used by professional audio apps (also by orchetect's MIDIKit). Better choice than ExistentialAudio/SwiftOSC which is older and less actively maintained. |
| **Swift Argument Parser** (apple/swift-argument-parser) | 1.5+ | (Optional) Tiny CLI helper for the calibration / channel-test mode | If we ship a `soundtemple-calibrate` command-line companion for venue staff to verify wiring. |
| **swift-log** (apple/swift-log) | 1.6+ | Structured logging to disk | Required for an unattended kiosk — when the venue calls saying "it died Friday," we need a rolling log on disk. Use `os_log` directly OR swift-log with a file backend; swift-log is friendlier for rolling files. |

**Deliberately NOT recommended as dependencies (use Apple frameworks directly):**

| Package | Why Skipped | Use Instead |
|---------|-------------|-------------|
| **AudioKit** (5.7+) | Excellent project, but it's a kitchen-sink wrapper around AVAudioEngine + Soundpipe. We need ~5 specific things (filter bank, level meters, multi-channel routing) — pulling in AudioKit's whole graph + Soundpipe C library is more surface area than warranted, and AudioKit's abstractions sometimes hide the channel-mapping plumbing we explicitly need to control. | AVAudioEngine + vDSP directly |
| **SoundpipeAudioKit** | Same reason; we don't need oscillator banks or DX7-style synthesis. | vDSP biquads |
| **JUCE / juce_swift** | Reserved for v2 audio core. Bringing JUCE into v1 means C++ build pipeline + Pro JUCE license question + lower SwiftUI interop ergonomics. v1 ships in 3 months; AVAudioEngine is sufficient. | (Defer to v2.) |

### Hardware (Pro Audio Interface)

| Interface | Channels | Connection | Driver | Recommended? |
|-----------|----------|------------|--------|--------------|
| **MOTU UltraLite mk5** | 18-in / 22-out | USB-C | Class-compliant + MOTU driver (driver adds onboard DSP mixer / loopback / latency tools) | **Primary recommendation.** Mature macOS support, MOTU ships drivers fast on macOS releases, onboard DSP is useful for emergency live monitoring, 22 outs gives 4× headroom over our 5 used. ~$700. |
| **RME Babyface Pro FS** | 12-in / 12-out | USB-C | Class-compliant + RME driver (legendary stability) | **Backup recommendation.** Best-in-class driver longevity (RME supports drivers for ≥10 years). More expensive (~$1k), fewer channels but plenty for our 5. Pick this if we need to outlast a Mac mini generation. |
| **Focusrite Scarlett 18i20 (4th Gen)** | 18-in / 20-out | USB-C | Class-compliant only | **Avoid as primary.** Class-compliant is fine functionally, but Focusrite's macOS driver story for Scarlett is thinner than MOTU/RME, and we want vendor-side investment for a permanent install. Acceptable as a budget fallback. |

All three are USB-C class-compliant — meaning they work with no driver installed via macOS's built-in USB Audio Class 2 driver. That is our **fallback path**: even if MOTU's driver breaks on a future macOS, the box still passes audio. This is a key resilience property of the install.

**What NOT to use:**
- Thunderbolt-only interfaces (e.g., Apollo Twin) — Apple silicon Mac minis have TB ports but USB-C is more universal for replacement units.
- HDMI audio extractor + AVR — adds latency and a failure point.
- Any driver-only interface (no class-compliant fallback). Avoid.

### Output Channel Topology

Because v1 needs only 5 mono outputs and any of the recommended interfaces has ≥10 mono outs available natively, we do **not** need a Core Audio Aggregate Device. We connect AVAudioEngine's output node directly to the interface and use `auAudioUnit.channelMap` to send our 5 mono mixer buses to physical outputs 1–5.

Aggregate Devices become relevant only if we ever combine the interface with the Mac's built-in output (e.g., to monitor on built-in speakers while the rig plays). Defer.

### Development Tools

| Tool | Purpose | Notes |
|------|---------|-------|
| **Xcode 16+** | IDE, Swift compiler, Instruments | Use Instruments → Audio template + Time Profiler for any DSP perf work. Required for notarization (latest stable Xcode at build time). |
| **swift-format** | Style enforcement | Apple's official formatter, low-config, runs in CI. |
| **xcodebuild + create-dmg** | Build automation | We will likely ship via a signed/notarized `.app` inside a `.dmg`. `create-dmg` (Sindre Sorhus) is the de-facto packaging script. |
| **Apple Developer Program ($99/yr)** | Developer ID Application certificate for signing | Mandatory. Without this the kiosk Mac will quarantine the app on every reboot via Gatekeeper. |
| **`notarytool`** (built into Xcode) | Submit signed builds for notarization | Replaces the deprecated `altool`. Must be in the build pipeline. |
| **Apple Configurator 2** | Provision the Mac mini in supervised mode for kiosk lockdown | Free from Mac App Store. Required for the cleanest "Single App Mode" experience. |

---

## Installation

```bash
# Xcode (from App Store) — gives us Swift toolchain, AVFoundation, ScreenCaptureKit, SwiftUI

# In Xcode: File → Add Package Dependencies →
#   https://github.com/orchetect/OSCKit          (visual companion OSC bridge)
#   https://github.com/apple/swift-log            (structured logging to file)
#   https://github.com/apple/swift-argument-parser (optional, for CLI calibration tool)

# Build helpers (Homebrew)
brew install create-dmg          # for packaging the .app into a signed .dmg
brew install swiftformat          # or use Apple's swift-format — pick one

# Notarization (built into Xcode, but verify)
xcrun notarytool --version
```

---

## Persistence: SwiftData vs Codable+JSON

**Recommendation: Codable+JSON files in `~/Library/Application Support/SoundTemple/Presets/` for v1; revisit SwiftData if presets cross ~hundreds and need indexed query.**

Rationale:
- v1 has maybe 20 named presets ("Sensitive seniors evening", "High-intensity Friday"). A flat directory of JSON files is the simplest, most-recoverable, most-greppable storage.
- JSON files survive corruption better than a SQLite store — the operator can hand-edit one if needed, and a single bad preset doesn't poison the whole library.
- SwiftData adds a migration burden the moment we change a preset's schema. JSON gives us hand-rolled migration via `Decoder.decoderUserInfoKey` version tags, which is fine at our scale.
- We get atomic writes via `Data.write(to:options:.atomic)` for free.
- Backup is `cp -R` of one folder.

When SwiftData would win: if presets become a UGC library with search, tags, multi-criteria filters. Not v1.

Confidence: **HIGH**.

---

## SwiftUI vs AppKit: The Hybrid Recommendation

**Use SwiftUI as the primary UI framework, AppKit for window-level kiosk behavior and any sub-pixel-perfect controls.**

What goes in SwiftUI:
- Octagon stage view (Canvas or SwiftUI shapes — the Canvas API is fine for the geometry in `prototype-v1.html`)
- Channel strip rail
- Modal preset picker, settings sheet
- Live meters (use `TimelineView` + a downsampled level publisher)
- Tooltips, hover states

What requires AppKit:
- The host `NSWindow` — we need to:
  - Set `collectionBehavior = [.fullScreenPrimary, .stationary]`
  - Apply `NSApplication.PresentationOptions` to hide the menu bar and Dock (`.hideDock`, `.hideMenuBar`, `.disableProcessSwitching`, `.disableForceQuit`, `.disableSessionTermination`)
  - Override `NSApp.activationPolicy = .accessory` to keep the app from showing in Cmd-Tab if desired
- A small `NSViewRepresentable` wrapper if we find SwiftUI's `Slider` insufficiently responsive on a touch monitor (likely fine, but reserve the option)
- Touch-event handling: macOS treats touch monitors as mice/trackpads at the SwiftUI layer. SwiftUI's `Gesture` API is sufficient for tap/drag/long-press. Only drop to `NSEvent` if we measure unacceptable latency on the deployment hardware.

Confidence: **HIGH** for the split; **MEDIUM** that no AppKit drop-down is needed for sliders — verify with a touch monitor in hand.

---

## Real-Time Audio Thread Discipline (CRITICAL — flag for ARCHITECTURE.md)

The audio render thread inside AVAudioEngine has hard real-time constraints. Inside `AVAudioSourceNode`/`AVAudioSinkNode` blocks and inside any custom AU render block:

- **No Swift/Objective-C runtime calls.** No `as?`, no method dispatch through protocols, no allocations. Use plain C-style code, raw pointers, and stack-allocated buffers.
- **No locks.** No `os_unfair_lock`, no `DispatchQueue.sync`, no `pthread_mutex`. Use lock-free ring buffers (`TPCircularBuffer` is the gold standard from Michael Tyson, or roll our own with `std::atomic`-style operations) for moving data between the audio thread and the UI thread.
- **No memory allocation.** Pre-allocate every buffer at engine startup. No `Array.append`, no `String` formatting, no `Data` allocations.
- **No file I/O.** Logging goes to a lock-free queue that a worker thread drains.
- **Deadline budget at 48 kHz / 256-sample buffer:** ~5.3 ms wall-clock to produce one buffer. Stay under 50 % of that.

This is the #1 source of glitches in Swift audio apps and the reason most pro audio code drops to C/C++. We can stay in Swift IF we treat the render closures as a separate language: imperative, allocation-free, no protocol conformance checks. Mark these blocks with `// MARK: REAL-TIME — NO ALLOC, NO LOCKS, NO SWIFT RUNTIME` so future-us doesn't accidentally `print()` from inside one.

This concern dominates v1's architecture and is the motivation for the v2 JUCE/C++ option.

Confidence: **HIGH**.

---

## Build / Sign / Notarize / Deploy — Kiosk Pipeline

```
1. Build:          xcodebuild -scheme SoundTemple -configuration Release archive
2. Export .app:    xcodebuild -exportArchive  (with Developer ID export options plist)
3. Sign:           Already done by Xcode using "Developer ID Application: <Team>" cert
                   + hardened runtime + audio-input + screen-recording entitlements
4. Notarize:       xcrun notarytool submit SoundTemple.app.zip --wait
5. Staple:         xcrun stapler staple SoundTemple.app
6. Package:        create-dmg SoundTemple.dmg SoundTemple.app  (then sign+notarize the dmg)
7. Install on Mac mini: drag to /Applications
8. Configure Mac mini for kiosk:
   a. System Settings → Users → Login Options → Auto-login as the kiosk user
   b. System Settings → General → Login Items → add SoundTemple.app
   c. Place a LaunchAgent plist at ~/Library/LaunchAgents/audio.soundtemple.kiosk.plist
      with KeepAlive = true and RunAtLoad = true so the app respawns on crash
   d. System Settings → Energy → Prevent automatic sleeping when display is off,
      Restart automatically after a power failure
   e. System Settings → Software Update → DISABLE auto-update (we control the macOS version)
   f. Within app: NSWindow presentation options to hide menu bar / Dock
9. Test recovery: pull the power cord 5×, confirm the app comes back to operator UI in <30s
```

Required entitlements in the `.entitlements` file:
- `com.apple.security.device.audio-input` — for any audio input (microphone or system loopback)
- `com.apple.security.app-sandbox` — **do NOT enable** for v1; sandboxing breaks `KeepAlive` LaunchAgents and complicates ScreenCaptureKit's TCC prompt. We are Developer-ID-distributed, not App Store, so sandbox is optional and we skip it.
- Hardened Runtime: ON (required for notarization)
- Screen Recording permission: granted once via the macOS TCC prompt on first launch. This survives reboots. Document in the install runbook.

**MDM/Apple Configurator alternative:** For a single venue install, the LaunchAgent + auto-login + login-item path is sufficient and avoids MDM enrollment cost. If we ever ship to multiple venues, switch to Apple Configurator's Autonomous Single App Mode (ASAM) which is bulletproof but requires supervising the Mac.

Confidence: **HIGH** for the signing/notarization steps; **MEDIUM** for the LaunchAgent specifics (Apple periodically tightens sandboxing for LaunchAgents — verify against current macOS at deploy time).

---

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| **BlackHole / Soundflower / Loopback** as the audio capture path | Adds a kernel-extension-class dependency the user must install separately, complicates the audio routing graph, requires the user to set their system output to BlackHole (which silences their speakers — surprising for venue staff), and must be re-installed/re-configured on every macOS upgrade. ScreenCaptureKit is the native, first-party path that none of those drawbacks. The only reason to use BlackHole now is if you must support macOS 12 or earlier — we don't. | ScreenCaptureKit `SCStream` with `capturesAudio = true` |
| **iPad as the primary brain (any framework)** | iOS sandbox blocks system-audio capture. ScreenCaptureKit on iPadOS does not support system audio. Already ruled out in PROJECT.md. | macOS Mac mini |
| **Web Audio API in production** | `getDisplayMedia` audio is fragile, requires per-session re-share with a system prompt, breaks differently across Safari/Chrome/Firefox, and `AudioWorkletNode` real-time guarantees are weaker than Core Audio's. The HTML prototype stays as a visual reference. | Native AVAudioEngine |
| **AudioKit as a primary dependency** | Excellent library but adds Soundpipe (C) + a graph wrapper we don't need. We're closer to "build a custom audio app on AVAudioEngine" than "build a synth." | AVAudioEngine + vDSP directly |
| **JUCE in v1** | C++ toolchain in a Swift project, license question, longer ramp. Reserved for v2 if we need a real-time DSP boost. | AVAudioEngine + vDSP for v1 |
| **CoreData** | SwiftData supersedes it; if we don't need SwiftData, JSON is simpler. CoreData has a steeper learning curve and worse Swift ergonomics. | Codable+JSON for v1 |
| **SwiftOSC** | Older OSC library, less actively maintained, uses older Swift conventions. | OSCKit (orchetect) |
| **App Store distribution** | App Store sandbox would break: ScreenCaptureKit TCC flow has friction in sandbox; LaunchAgent restart-on-crash is restricted; we'd need to remove the operator-friendly `KeepAlive`. | Developer ID + notarization, distribute via signed `.dmg` directly to the venue's Mac mini |
| **macOS auto-update on the deployment Mac** | A surprise OS update during a Friday-night session will brick the install. Apple has shipped macOS revisions that break ScreenCaptureKit (15.0 → 15.1). | Pin macOS, update only during scheduled maintenance windows |
| **Cmd+Q / Cmd+H reachable for venue staff** | A guest pressing Cmd+Q kills the session. | Use NSApplication presentation options + restrict the kiosk user account; if needed, swallow Cmd+Q in `applicationShouldTerminate` and require an admin gesture (e.g., 5-second three-finger hold) to actually quit. |

---

## Stack Patterns by Variant

**If we add AI stem separation in v2:**
- Use **CoreML** with a quantized htdemucs / Spleeter-class model.
- Run on the Apple Neural Engine (ANE) via `MLComputeUnits.all`.
- Process in 4–6 second windows in a background `OperationQueue`, write stems to a ring buffer, crossfade in.
- This adds NO runtime dependencies beyond what's already in the box.

**If we add an iPad operator UI in v2:**
- Keep the Mac mini as the audio brain.
- iPad runs a thin SwiftUI app over the local network.
- Bridge protocol: **OSC over UDP** (already chosen for the visualizer) — same OSCKit dependency on both ends. No new tech.

**If we add a separate visualizer display in v1:**
- Mac mini drives a second HDMI output running a Three.js or native Metal visualizer in a borderless full-screen browser/app.
- Brain → visualizer protocol: OSC over `localhost:9000` carrying per-band level + transducer fire events at 60 Hz.
- This is what OSCKit is in the stack for.

---

## Version Compatibility

| Component | Compatible With | Notes |
|-----------|-----------------|-------|
| Xcode 16.x | Swift 6.0, macOS 15 SDK | Required for ScreenCaptureKit microphone-capture API additions; targets back to macOS 14.4. |
| AVAudioEngine | macOS 10.15+ | Stable for years. The APIs we use (AVAudioSourceNode, AVAudioSinkNode) are 10.15+. |
| ScreenCaptureKit audio | macOS 13.0+ (recommend 14.4+) | 13.x had bugs; 15.0 had a regression; 14.4 and 15.1+ are the sweet spots. |
| SwiftData | macOS 14.0+ | We're punting to JSON for v1, so this is informational. |
| OSCKit (orchetect) | Swift 5.5+, macOS 10.15+ | No version pin issues anticipated. |
| MOTU driver | Vendor-distributed, MOTU ships per-macOS update | Class-compliant fallback always works. |

---

## Sources

- [Apple — ScreenCaptureKit documentation](https://developer.apple.com/documentation/screencapturekit/) — verified API surface, audio-output stream type — **HIGH**
- [Apple — Capturing screen content in macOS sample code](https://developer.apple.com/documentation/ScreenCaptureKit/capturing-screen-content-in-macos) — confirmed `capturesAudio` + `SCStreamOutputType.audio` pattern — **HIGH**
- [Apple — AVAudioEngine documentation](https://developer.apple.com/documentation/avfaudio/avaudioengine) — node graph contract, real-time render constraints — **HIGH**
- [Apple — AVAudioSourceNode documentation](https://developer.apple.com/documentation/avfaudio/avaudiosourcenode) — confirmed real-time block constraints — **HIGH**
- [Apple — vDSP.FFT documentation](https://developer.apple.com/documentation/accelerate/vdsp/fft) — Accelerate FFT and biquad APIs — **HIGH**
- [Apple — Signing Mac Software with Developer ID](https://developer.apple.com/developer-id/) — distribution model — **HIGH**
- [Apple — Set Single App Mode in Apple Configurator](https://support.apple.com/guide/apple-configurator-mac/set-single-app-mode-cadbf9c172/mac) — kiosk lockdown path — **HIGH**
- [Tasty Pixel — Four common mistakes in audio development](https://atastypixel.com/four-common-mistakes-in-audio-development/) — canonical reference for real-time audio thread rules — **HIGH** (Michael Tyson is the author of TPCircularBuffer)
- [orjpap blog — AVAudioSourceNode/SinkNode guide](https://orjpap.github.io/swift/real-time/audio/avfoundation/2020/06/19/avaudiosourcenode.html) — practical Swift example — **MEDIUM** (older, but confirmed against current Apple docs)
- [GitHub — orchetect/OSCKit](https://github.com/orchetect/OSCKit) — verified active maintenance, SPM, OSC 1.1 — **HIGH**
- [GitHub — AudioKit/AudioKit](https://github.com/audiokit/AudioKit) — verified current version 5.7.x for the "what we're not pulling in" decision — **HIGH**
- [GitHub Issue — ScreenCaptureKit -3805 on macOS 15](https://github.com/ronaldoussoren/pyobjc/issues/647) — verified the macOS 15.0 audio capture regression — **MEDIUM** (third-party report, but consistent with Apple forum posts)
- [Apple Developer Forums — AVAudioEngine and Multiroute](https://developer.apple.com/forums/thread/15416) — channel-mapping pattern via `auAudioUnit.channelMap` — **MEDIUM** (forum post, but pattern is widely used)
- [Apple — Create an Aggregate Device](https://support.apple.com/en-us/102171) — ruled out as unnecessary for our case — **HIGH**
- [Alin Panaitiu — Restarting macOS apps automatically on crash](https://notes.alinpanaitiu.com/Restarting-macOS-apps-automatically-on-crash) — LaunchAgent KeepAlive recipe — **MEDIUM**
- [Eclectic Light — AppKit and SwiftUI explainer (April 2026)](https://eclecticlight.co/2026/04/04/explainer-appkit-and-swiftui/) — current state-of-the-art for the SwiftUI/AppKit hybrid recommendation — **MEDIUM**
- [Sweetwater — MOTU UltraLite mk5 product page](https://www.sweetwater.com/store/detail/Ultralite5--motu-ultralite-mk5-18x22-usb-audio-interface/reviews) — hardware spec verification — **HIGH**

---

*Stack research for: SoundTemple — permanent macOS-native multi-channel haptic sound-bed installation.*
*Researched: 2026-04-25*
