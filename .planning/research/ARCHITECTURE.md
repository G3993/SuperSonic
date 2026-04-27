# Architecture Research

**Domain:** Real-time multi-channel audio kiosk (permanent macOS-native installation, AVAudioEngine + ScreenCaptureKit + Core Audio multi-out + SwiftUI operator UI + OSC visual companion)
**Researched:** 2026-04-25
**Confidence:** HIGH for the layered structure (it follows the canonical pro-audio-app pattern: capture → graph → render-thread vs. UI-thread bridge → outputs); HIGH for the audio-thread discipline (well-documented); MEDIUM for the specific build-order proposal (depends on team velocity).

> **Reading guide.** This document defines *how the SoundTemple Swift app is structured at the module level*. It is not a class-by-class design — that lives in the codebase. It is the contract between phases of the roadmap: what's a component, what does it own, who is allowed to talk to whom, and on which thread. Two ideas dominate everything below: **(1) the audio render thread is a separate language** (no Swift runtime, no allocations, no locks), and **(2) the rest of the app talks to it through one — and only one — bridge: a lock-free ring buffer for outbound state (meters, FFT) and a lock-free command queue for inbound parameter updates.** Get those two things right and everything else falls into place.

---

## Big Picture: The Three-Realm Architecture

A SoundTemple-class app has three realms with strict, one-directional communication rules:

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                            UI REALM (main thread)                             │
│  ┌─────────────┐   ┌──────────────┐   ┌──────────────┐   ┌────────────────┐ │
│  │ OperatorUI  │   │ ServiceMode  │   │ Calibration  │   │  PresetPicker  │ │
│  │  (SwiftUI)  │   │   (SwiftUI)  │   │  (SwiftUI)   │   │   (SwiftUI)    │ │
│  └──────┬──────┘   └───────┬──────┘   └──────┬───────┘   └───────┬────────┘ │
│         │                  │                 │                   │          │
│         └──────────────────┴─────────┬───────┴───────────────────┘          │
│                                      │                                       │
│                            ┌─────────▼──────────┐                            │
│                            │  AppState          │  @Observable view models  │
│                            │  (ObservableObject)│  derived from MeterStore  │
│                            └─────────┬──────────┘                            │
└───────────────────────────────────────┼───────────────────────────────────────┘
                                        │
              ┌─────────────────────────┼─────────────────────────┐
              │                         │                         │
              │  COMMAND QUEUE          │  METER PUBLISHER        │
              │  (lock-free SPSC,       │  (CADisplayLink @60Hz   │
              │   UI → audio writes)    │   reads MeterStore;     │
              │  set master gain,       │   throttled @Combine    │
              │   set zone gain,        │   for slower SwiftUI    │
              │   mute/solo, profile,   │   subscribers)          │
              │   panic stop, etc.      │                         │
              │                         │                         │
              ▼                         ▲                         │
┌──────────────────────────────────────┴────────────────────────────────────────┐
│                       WORKER REALM (background queues)                         │
│                                                                                │
│  ┌──────────────┐   ┌───────────────┐   ┌──────────────┐   ┌────────────────┐│
│  │ Capture      │   │ OSCEmitter    │   │ PresetStore  │   │ Logger         ││
│  │ Source       │   │ (UDP packets, │   │ (JSON write, │   │ (swift-log,    ││
│  │ (SCStream    │   │  60Hz OSC out │   │  atomic,     │   │  rolling files,││
│  │  delegate    │   │  to visualizer│   │  sandbox-    │   │  crash report) ││
│  │  callback)   │   │  bus)         │   │  safe path)  │   │                ││
│  └──────┬───────┘   └───────┬───────┘   └──────┬───────┘   └────────┬───────┘│
│         │                   │                   │                    │        │
│         │  CMSampleBuffer   │  reads MeterStore │  Codable<->JSON    │        │
│         │  audio frames     │  (snapshot)       │  files in          │        │
│         ▼                   │                   │  ~/Library/AS/     │        │
│   ┌──────────────────┐      │                   │                    │        │
│   │  Capture Ring    │      │                   │                    │        │
│   │  Buffer          │      │                   │                    │        │
│   │  (lock-free,     │      │                   │                    │        │
│   │   producer:      │      │                   │                    │        │
│   │   capture cb;    │      │                   │                    │        │
│   │   consumer:      │      │                   │                    │        │
│   │   audio render)  │      │                   │                    │        │
│   └────────┬─────────┘      │                   │                    │        │
└────────────┼────────────────┼───────────────────┼────────────────────┼────────┘
             │                │                   │                    │
             │                │                   │                    │
┌────────────┼────────────────┼───────────────────┼────────────────────┼────────┐
│            │   AUDIO REALM (real-time render thread — NO RUNTIME, NO ALLOC)   │
│            │                │                   │                    │        │
│            ▼                ▲                   ▲                    │        │
│   ┌────────────────────────────────────────────────────────────────┐ │        │
│   │                        AVAudioEngine                            │ │        │
│   │                                                                 │ │        │
│   │  ┌──────────┐    ┌─────────┐    ┌──────────┐   ┌────────────┐  │ │        │
│   │  │ Source   │───►│ Band    │───►│  Per-    │──►│  Mixer     │  │ │        │
│   │  │ Node     │    │ Split   │    │  zone    │   │  + ChMap   │  │ │        │
│   │  │ (drains  │    │ (vDSP   │    │  Limiter │   │  (5 mono → │  │ │        │
│   │  │ Capture  │    │ biquads)│    │  + gain  │   │  HW outs   │  │ │        │
│   │  │ Ring     │    │ Linkw-  │    │  + mute) │   │  1..5)     │  │ │        │
│   │  │ Buffer)  │    │ Riley   │    │  ×5      │   │            │  │ │        │
│   │  └──────────┘    │ 4-pole  │    └──────────┘   └─────┬──────┘  │ │        │
│   │                  └────┬────┘                          │         │ │        │
│   │                       │ Sink Node taps post-split    │         │ │        │
│   │                       │ (per-zone RMS, peak, FFT)    │         │ │        │
│   │                       │                               │         │ │        │
│   │                       ▼                               ▼         │ │        │
│   │                ┌──────────────────────────────────────────┐    │ │        │
│   │                │        MeterStore (lock-free)            │────┼─┼────────┘
│   │                │  per-zone RMS [5], peak [5], FFT bins,   │    │ │  reads
│   │                │  limiter-hit flags, current track ID     │    │ │  out for
│   │                │  Producer: render thread (atomic store)  │    │ │  UI/OSC
│   │                │  Consumer: any thread (atomic load)      │    │ │
│   │                └──────────────────────────────────────────┘    │ │
│   │                                                                 │ │
│   │                       ▲                                         │ │
│   │                       │ Command Queue drained at top of         │ │
│   │                       │ each render block (no malloc)           │ │
│   │                       │                                         │ │
│   └────────────────────────────────────────────────────────────────┘ │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
                                        │
                                        ▼
                            ┌──────────────────────┐
                            │  Pro Audio Interface  │
                            │  (MOTU UltraLite mk5) │
                            │  outputs 1..5 →       │
                            │  amps → transducers   │
                            └──────────────────────┘
```

The two arrows that cross from the audio realm to anywhere else are:

1. **MeterStore (audio → world):** atomic writes from the render thread into a small flat struct of doubles/floats. Anyone — UI, OSC, logger — reads it without coordination. No callbacks fire from the audio thread.
2. **Command Queue (world → audio):** lock-free single-producer-single-consumer (SPSC) queue. UI pushes a `Command` enum (Plain Old Data only). Render thread drains it once per render cycle, applies parameters, moves on.

That is the entire bridge. **Every other component lives strictly in one realm and never crosses.**

---

## Component Catalogue

This is the canonical list of modules. The roadmap should treat each row as a buildable unit.

| Component | Realm | Responsibility | Key APIs / files | Talks to |
|-----------|-------|---------------|------------------|----------|
| **CaptureSource** | Worker | Owns one of: `SCStream` (system audio), `AVAudioFile` (file playback), or test-tone generator. Receives `CMSampleBuffer`, converts to `AVAudioPCMBuffer` of the engine's render format, writes interleaved float frames into the Capture Ring Buffer. | `ScreenCaptureKit`, `AVAudioFile`, custom `RingBuffer` | Capture Ring Buffer (write) |
| **CaptureRingBuffer** | Bridge (audio↔worker) | Lock-free SPSC ring buffer of float frames. Pre-allocated at engine startup. Sized for 250–500 ms of audio (handles capture jitter). One producer (capture), one consumer (audio source node). | `TPCircularBuffer`-style C buffer or pure Swift atomic-index ring | Capture worker (writer); AudioGraph source node (reader) |
| **AudioEngine** | Owns audio realm | Owns the `AVAudioEngine` instance, its lifecycle (start/stop/restart on HAL fault), the channel map to the hardware interface, and the Command Queue. **The only thing in the project that touches `AVAudioEngine` directly.** | `AVAudioEngine`, `AVAudioFormat`, `auAudioUnit.channelMap` | AudioGraph (creates nodes), CommandQueue (drains), MeterStore (writes via render thread), HALWatcher |
| **AudioGraph** | Audio realm | The actual node topology. Constructs `AVAudioSourceNode` (drains capture ring), the band-split chain (5× biquad cascades via `vDSP_biquadm` inside an `AVAudioSourceNode` per zone, OR a single source node that splits internally), per-zone limiter+gain+mute nodes, the mixer that targets channels 1..5. Pure DSP wiring. | `AVAudioSourceNode`, `AVAudioSinkNode`, `Accelerate.vDSP_biquadm`, `AVAudioMixerNode` | MeterStore (writes from sink nodes), CommandQueue (reads parameters) |
| **MeterStore** | Bridge (audio→world) | Flat C-struct (or Swift struct of `Atomic<Float>`) holding the latest per-zone RMS, peak, FFT magnitude bins (e.g. 64), limiter-hit flags, and a render-frame counter. Render thread writes; everyone else reads. **No locks, no allocations, no Combine subscriptions on the producer side.** | `Atomic<Float>` (Swift 5.10+) or `_Atomic` C primitives | AudioGraph sink nodes (writer); MeterPublisher, OSCEmitter, Logger (readers) |
| **CommandQueue** | Bridge (world→audio) | Lock-free SPSC queue of `Command` enums (plain value types: `setMasterGain(Float)`, `setZoneGain(zone:Int, db:Float)`, `setMute(zone:Int, on:Bool)`, `setProfile(Profile)`, `loadPreset(...)`, `panicStop`, etc.). Pre-allocated capacity (e.g. 256 slots). UI pushes; render drains at the top of each render block. | Pure Swift SPSC ring with atomic indices, OR a `dispatch_data`-style approach | OperatorUI / SessionRunner (writers); AudioGraph (reader at top of render) |
| **MeterPublisher** | UI realm | Bridges `MeterStore` into SwiftUI. Driven by a `CADisplayLink` at the screen refresh rate (~60 Hz). On each tick, snapshots `MeterStore` into an `@Observable` view-model struct. Optionally fans out a downsampled stream (~30 Hz) over a Combine `Publisher` for any view that doesn't want the full rate. | `CADisplayLink`, `@Observable`, `Combine.Publisher` (optional) | MeterStore (reads); UI views (drives) |
| **SessionRunner** | UI realm (drives over CommandQueue) | Owns the *session* concept: the active preset, the audience profile, the optional time-based arc envelope, the session timer. Computes the master-fader curve over time and emits `setMasterGain` commands. Pure Swift, no audio. Hosts `SessionState` as `@Observable`. | `Foundation.Timer` or `AsyncStream`, `@Observable` | OperatorUI (reads/edits state); CommandQueue (writes); PresetStore (loads/saves) |
| **OperatorUI** | UI realm | The SwiftUI view tree the venue staff sees. Octagon stage, master fader, 5 zone strips with meters/mutes/faders, profile picker, transport, preset menu, contraindications card, session timer, panic-stop button. **Reads** `SessionState` and `MeterPublisher`; **writes** through SessionRunner (which writes through CommandQueue). | SwiftUI, AppKit (for `NSWindow` kiosk options), `Canvas` for octagon | SessionRunner (delegates writes), MeterPublisher (subscribes), PresetStore (via SessionRunner) |
| **ServiceMode** | UI realm | A separate SwiftUI scene reachable only by a deliberate gesture + PIN. Hosts: per-channel install-time gain trim editor, channel-map editor, audio-interface picker, log viewer/exporter, "quit app" button. Cannot be reached by a guest accidentally. | SwiftUI, AppKit | PresetStore (writes service-mode-only fields), CommandQueue (writes per-channel install trim), Logger (reads) |
| **CalibrationHarness** | UI realm + audio realm cooperator | Test-signal generator (pink noise, 1 kHz tone, channel-walk sequence) and verification UI. Bypasses the band-split entirely — sends the test signal directly to one output channel at a time and asks the operator to confirm the right transducer is firing. Inhabits the same `AudioGraph` but with a swapped source node (or with the source node configured to emit test signal instead of draining the capture ring). | `vDSP` (noise generation), small SwiftUI flow | AudioGraph (swaps source mode via Command), OperatorUI (modal flow) |
| **PresetStore** | Worker realm | Persistence of named presets and service-mode settings. Reads/writes JSON files in `~/Library/Application Support/SoundTemple/Presets/`. Atomic writes. Versioned schema. **No SwiftData in v1** (per STACK.md). | `Codable`, `JSONEncoder`/`Decoder`, `Data.write(to:options:.atomic)` | SessionRunner (loads/saves), ServiceMode (writes service-only fields) |
| **OSCEmitter** | Worker realm | Pulls a snapshot of `MeterStore` at ~60 Hz and bundles it into OSC packets sent over UDP to the visualizer process (`localhost:9000` by default; configurable). Lives entirely off the audio thread; if it's slow, it skips a frame — never blocks the render thread. | `OSCKit`, `Network.framework` UDP | MeterStore (reads) |
| **HALWatcher** | Worker realm | Subscribes to Core Audio HAL device-changed notifications. On audio-interface unplug/replug, asks AudioEngine to stop, reconfigure, and restart with the channel map preserved. Logs the event. | `AudioToolbox`, `AudioObjectAddPropertyListener` | AudioEngine (commands restart) |
| **Logger** | Worker realm | Structured logging to rolling files in `~/Library/Logs/SoundTemple/`. Audio thread does NOT log directly; instead it sets a flag in `MeterStore` (e.g. "limiter hit on zone 3") that a low-rate worker reads and turns into a log line. | `swift-log` with file backend | MeterStore (reads flags), every component (writes events) |
| **KioskHost** | UI realm | The `NSApplication` subclass / `App` struct that owns the host `NSWindow`, sets `NSApp.presentationOptions = [.hideMenuBar, .hideDock, .disableProcessSwitching, .disableForceQuit]`, full-screens the app, intercepts Cmd-Q, hosts the `OperatorUI` scene. | `AppKit`, `SwiftUI.App` | OperatorUI (presents) |

---

## Recommended Project Structure

Xcode project layout. Folder-per-realm at the top so the boundary stays visible in the file navigator.

```
SoundTemple/
├── SoundTemple.xcodeproj
├── SoundTempleApp.swift                # @main App entry; hands off to KioskHost
├── Audio/                               # AUDIO REALM — render-thread code lives here
│   ├── AudioEngine.swift                #   AVAudioEngine lifecycle, channel map, start/stop
│   ├── AudioGraph.swift                 #   Node topology construction
│   ├── BandSplitProcessor.swift         #   vDSP_biquadm Linkwitz-Riley 4-pole crossovers
│   ├── ZoneChannel.swift                #   Per-zone limiter + gain + mute + RMS/peak
│   ├── ChannelMapper.swift              #   auAudioUnit.channelMap helpers
│   ├── CalibrationSignals.swift         #   Pink noise, sine, channel-walk generators
│   ├── HALWatcher.swift                 #   Device-change notifications
│   └── RealTime/                        #   ALL files in here are NO-ALLOC NO-LOCK NO-SWIFT-RUNTIME
│       ├── CaptureRingBuffer.swift      #   SPSC ring of audio frames (capture → render)
│       ├── CommandQueue.swift           #   SPSC ring of parameter commands (UI → render)
│       ├── MeterStore.swift             #   Atomic flat struct (audio → everyone)
│       ├── BiquadCascade.swift          #   vDSP_biquadm wrapper, pre-allocated
│       └── README.md                    #   "REAL-TIME RULES" enforcement doc
├── Capture/                             # WORKER REALM — capture sources
│   ├── CaptureSource.swift              #   Protocol; one of:
│   ├── ScreenCaptureSource.swift        #     SCStream-driven system audio
│   ├── FileCaptureSource.swift          #     AVAudioFile playback
│   └── TestToneSource.swift             #     Sine/pink for calibration
├── UI/                                  # UI REALM — SwiftUI + AppKit
│   ├── KioskHost.swift                  #   NSWindow, presentationOptions, full-screen
│   ├── OperatorView.swift               #   The one-screen operator UI
│   ├── Octagon/                         #     Octagon stage (Canvas)
│   │   ├── OctagonView.swift
│   │   └── ZoneRing.swift
│   ├── ChannelStrip/                    #     Per-zone fader + meter + mute
│   │   ├── ChannelStripView.swift
│   │   └── MeterView.swift              #     Reads MeterPublisher
│   ├── ProfilePicker/
│   ├── PresetMenu/
│   ├── ContraindicationsCard/
│   ├── PanicStop/
│   ├── ServiceMode/                     #     Hidden behind PIN
│   │   ├── ServiceModeView.swift
│   │   ├── ChannelTrimEditor.swift
│   │   ├── InterfacePicker.swift
│   │   └── LogViewer.swift
│   ├── CalibrationFlow/                 #     T11 calibration UI
│   └── ViewModels/
│       ├── AppState.swift               #     @Observable root
│       ├── SessionState.swift           #     @Observable (owned by SessionRunner)
│       └── MeterPublisher.swift         #     CADisplayLink driver
├── Session/                             # WORKER/UI HYBRID — pure Swift
│   ├── SessionRunner.swift              #   Owns session lifecycle, drives CommandQueue
│   ├── Profile.swift                    #   Sensitive/Standard/Intense data model
│   ├── ArcEnvelope.swift                #   Time-based master curve (D9)
│   └── PanicStop.swift                  #   1.5s fade-to-silence command sequence
├── Persistence/                         # WORKER REALM
│   ├── PresetStore.swift                #   JSON files in ~/Library/Application Support
│   ├── Preset.swift                     #   Codable model
│   └── PresetMigration.swift            #   Versioned schema migration
├── OSC/                                 # WORKER REALM
│   ├── OSCEmitter.swift                 #   60 Hz snapshot → OSCKit → UDP
│   └── OSCSchema.swift                  #   Address patterns, units, scaling
├── Logging/                             # WORKER REALM
│   └── Logger.swift                     #   swift-log + file backend
├── Resources/
│   ├── Assets.xcassets
│   ├── PinkNoise.wav                    #   Pre-bounced calibration signal
│   └── ChannelTest.wav                  #   Per-channel ID announcement
├── Entitlements/
│   └── SoundTemple.entitlements         #   audio-input, hardened runtime, NO sandbox
└── Tests/
    ├── AudioTests/
    │   ├── BandSplitTests.swift         #   Offline render → expected magnitudes
    │   ├── LimiterTests.swift           #   Sweep input, assert ceiling
    │   └── RingBufferTests.swift        #   Producer/consumer fuzz under contention
    ├── SessionTests/
    │   ├── ArcEnvelopeTests.swift
    │   └── PresetMigrationTests.swift
    └── IntegrationTests/
        └── EndToEndOfflineRender.swift  #   File → engine → captured 5-channel out
```

### Structure Rationale

- **`Audio/RealTime/` is a sub-folder, not just a comment convention.** Anything inside that folder must obey the real-time rules. Code review rule: a PR that adds a new file to `RealTime/` triggers a manual audit. Anything outside that folder is allowed to allocate, lock, and use the Swift runtime.
- **`Capture/` is separate from `Audio/`** because capture sources run on `SCStream` delegate queues (worker threads), not the audio render thread. They feed the audio realm through `CaptureRingBuffer` — the only handoff point.
- **`UI/ViewModels/` exists to separate observable state from view code.** `AppState` is the root; views observe slices of it. Keeps SwiftUI files small and lets us unit-test view logic without rendering.
- **`Session/` is its own folder, not a subfolder of `UI/`,** because session logic is pure Swift business logic that should be testable without spinning up an audio engine. SessionRunner can be driven by tests with a fake CommandQueue.
- **`Tests/IntegrationTests/EndToEndOfflineRender.swift` is non-negotiable** — it lets us validate the full audio chain by running the engine in offline-render mode (`AVAudioEngine.enableManualRenderingMode(_:format:maximumFrameCount:)`) on a known input file and asserting the captured 5-channel output matches expected band magnitudes. This is how we regression-test the audio chain without a hardware interface in CI.

---

## Architectural Patterns

### Pattern 1: The Audio-to-World Bridge (Lock-Free Snapshot)

**What:** The render thread writes a flat struct of atomic primitives. Any other thread reads it. No callbacks fire from the render thread; readers poll on their own clock.

**When to use:** Always, for everything that flows audio → UI/OSC/logger. Per-zone RMS, per-zone peak, FFT bins, limiter-hit flags, current frame index, "is engine running" status.

**Trade-offs:**
- **Pros:** Zero coordination cost on the producer side; multiple readers don't block the writer or each other; no risk of inverting priority into the audio thread.
- **Cons:** Readers can miss intermediate values (which is fine for meters — only the latest matters); requires a clock on the reader side (CADisplayLink for UI, repeating timer for OSC).

**Sketch:**

```swift
// MeterStore.swift — lives in Audio/RealTime/
// REAL-TIME PRODUCER, ANY-THREAD CONSUMER
final class MeterStore {
    // 5 zones, atomic floats. Apple silicon: aligned 4-byte loads/stores are atomic by ISA.
    // For portable safety, wrap in Atomic<Float> (Swift 5.10+) or _Atomic in C.
    private var rmsStorage: ContiguousArray<Float> = .init(repeating: 0, count: 5)
    private var peakStorage: ContiguousArray<Float> = .init(repeating: 0, count: 5)
    private var fftMagStorage: ContiguousArray<Float> = .init(repeating: 0, count: 64)
    private var limiterHitStorage: ContiguousArray<UInt32> = .init(repeating: 0, count: 5)
    private var renderFrame: UInt64 = 0  // monotonic; incremented by render thread

    // PRODUCER — render thread only
    @inlinable
    func writeRMS(_ values: UnsafePointer<Float>, count: Int = 5) {
        // Plain stores. On arm64/x86_64 with aligned 4-byte writes, naturally atomic.
        // Stay away from Array.withUnsafeMutableBufferPointer if it might COW;
        // pre-allocate ContiguousArray with .reserveCapacity at init.
        for i in 0..<count {
            rmsStorage[i] = values[i]
        }
    }

    // CONSUMER — any thread
    func snapshot() -> Snapshot {
        Snapshot(
            rms: Array(rmsStorage),     // copy out, then we're decoupled
            peak: Array(peakStorage),
            fftMag: Array(fftMagStorage),
            limiterHit: Array(limiterHitStorage),
            frame: renderFrame
        )
    }
}
```

> **Why this is safe in Swift specifically:** Swift's `ContiguousArray` of POD does not call any reference-counted machinery on element access. Pre-allocating the storage at init means no COW on writes. On Apple silicon, aligned 4-byte writes are atomic at the ISA level. For belt-and-suspenders, use `Atomic<Float>` from the Swift standard library (5.10+) — it compiles to the same instructions but documents intent.

---

### Pattern 2: The World-to-Audio Bridge (Lock-Free Command Queue)

**What:** The UI pushes commands as plain value types into an SPSC ring. The render thread drains the queue at the top of each render block and applies parameters before processing samples.

**When to use:** Every parameter change. Master gain, zone gain, mute, profile change, panic stop, switch capture source, load preset.

**Trade-offs:**
- **Pros:** UI never blocks waiting on the render thread; render thread never has to lock; commands are atomic (a command either lands fully or not at all).
- **Cons:** Commands are eventually-consistent — there's a one-buffer (~5 ms) latency between UI tap and audio change. For a haptic bed, that's inaudible. Don't use this pattern for things that need sample-accurate timing within a single buffer (we don't have any of those).

**Sketch:**

```swift
// CommandQueue.swift — lives in Audio/RealTime/
// SPSC ring of POD commands. Pre-allocated.
enum AudioCommand {
    case setMasterGainDB(Float)
    case setZoneGainDB(zone: UInt8, db: Float)
    case setZoneMute(zone: UInt8, muted: Bool)
    case setProfile(ceilings: SIMD8<Float>)   // RMS ceilings per zone (5 used, 8-wide for SIMD)
    case loadPreset(id: UInt32)
    case panicStop
    case setCaptureSource(CaptureSourceID)
    case setChannelMap(SIMD8<Int8>)
    case noop
}

final class CommandQueue {
    private let capacity: Int = 256
    private var storage: ContiguousArray<AudioCommand>
    private var writeIdx: UInt64 = 0   // atomic
    private var readIdx: UInt64 = 0    // atomic

    init() {
        storage = .init(repeating: .noop, count: capacity)
    }

    // UI thread (or any non-audio thread)
    @discardableResult
    func push(_ cmd: AudioCommand) -> Bool {
        let w = writeIdx
        let r = readIdx
        if w - r >= UInt64(capacity) { return false }   // queue full — drop or warn
        storage[Int(w % UInt64(capacity))] = cmd
        writeIdx = w &+ 1
        return true
    }

    // Render thread — drained at the top of each render call
    @inlinable
    func drain(_ apply: (AudioCommand) -> Void) {
        var r = readIdx
        let w = writeIdx
        while r != w {
            apply(storage[Int(r % UInt64(capacity))])
            r = r &+ 1
        }
        readIdx = r
    }
}
```

> **Production note.** For real production safety use the `Atomic<UInt64>` indices from `Synchronization` (Swift 5.10+ / macOS 14+) so the compiler emits proper `ldar`/`stlr` ARM acquire/release pairs. The sketch above hides that for legibility.

---

### Pattern 3: One Owner Per Resource

**What:** Every long-lived resource (the `AVAudioEngine`, the `SCStream`, the OSC UDP socket, the `PresetStore` directory handle) has exactly one owner module. No singletons that anyone can grab. Other modules access through a method on the owner, returning value types.

**When to use:** Every resource. Especially the engine — multiple owners of `AVAudioEngine` is a recipe for crashes during reconfigure/restart.

**Trade-offs:**
- **Pros:** Lifetime is unambiguous; reconfiguration sequences (stop → swap channel map → start) cannot race with another module trying to use the engine; testing is trivial because you inject the owner.
- **Cons:** A small amount of plumbing — UI views can't reach down to the engine, they have to go through SessionRunner → CommandQueue. (This is the design; that plumbing is the point.)

---

### Pattern 4: The Render Block Is a Different Language

**What:** Inside any `AVAudioSourceNode.render` block, `AVAudioSinkNode.receive` block, or AU render callback, the code is treated as if it were C. No `as?`, no protocol dispatch, no `print`, no `Array.append`, no `String(format:)`, no `Data` allocations. Use raw pointers, stack scalars, pre-allocated `ContiguousArray<Float>`, `vDSP_*` calls, SIMD types.

**When to use:** Every line of code inside a render callback. Mark with `// MARK: REAL-TIME — NO ALLOC, NO LOCKS, NO SWIFT RUNTIME`.

**Trade-offs:**
- **Pros:** No glitches, no priority inversion, no surprise allocations from Swift's hidden machinery (e.g. existential boxes, COW on captured arrays).
- **Cons:** Looks ugly compared to "normal" Swift; future contributors will be tempted to "clean it up." Mitigation: doc comment + folder convention + PR review checklist.

**Sketch:**

```swift
// AudioGraph.swift — render closure for the band-split source node
let node = AVAudioSourceNode(format: engineFormat) { [weak self] silence, timestamp, frameCount, audioBufferList in
    // MARK: REAL-TIME — NO ALLOC, NO LOCKS, NO SWIFT RUNTIME
    guard let self else { silence.pointee = true; return noErr }

    // 1. Drain commands. apply(_:) only mutates pre-existing pre-allocated storage.
    self.commandQueue.drain(self.applyCommand)

    // 2. Read input frames from the capture ring (lock-free).
    let inputPtr: UnsafeMutablePointer<Float> = self.scratchInput
    let read = self.captureRing.read(into: inputPtr, frames: Int(frameCount))
    if read < Int(frameCount) {
        // underrun — fill the remainder with silence, log via flag (not via swift-log)
        memset(inputPtr.advanced(by: read), 0, (Int(frameCount) - read) * MemoryLayout<Float>.size)
        self.meterStore.flagUnderrun()  // atomic store; logger reads this from a worker
    }

    // 3. Apply 5× biquad cascade band split → 5 outputs.
    self.bandSplit.process(input: inputPtr, frames: Int(frameCount), outputs: self.zoneScratch)

    // 4. Per-zone limiter + gain + mute. Updates RMS/peak in MeterStore.
    self.zoneChain.process(zoneScratch: self.zoneScratch, frames: Int(frameCount), meters: self.meterStore)

    // 5. Write to the AVAudioEngine output buffer list.
    let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
    for ch in 0..<5 {
        let dst = abl[ch].mData!.assumingMemoryBound(to: Float.self)
        memcpy(dst, self.zoneScratch[ch], Int(frameCount) * MemoryLayout<Float>.size)
    }
    return noErr
}
```

---

### Pattern 5: Offline Render for Tests

**What:** `AVAudioEngine.enableManualRenderingMode(.offline, ...)` lets us drive the engine from a test with a known input file and capture the 5-channel output buffer-by-buffer. Tests assert spectral properties of the output.

**When to use:** Every audio-correctness test. Band split crossover frequencies. Limiter ceilings. Gain staging. Channel mapping. Calibration signals.

**Trade-offs:**
- **Pros:** No hardware needed for CI; deterministic; fast; tests measurably what the engine produces.
- **Cons:** Doesn't test the live capture path (SCStream is hard to drive in tests); doesn't test the actual HAL output (no real interface in CI). Cover those with manual integration tests on the deployment Mac.

---

## Data Flow

### Path A: Audio Sample Flow (Capture to Output)

```
┌─────────────────────────────────────────────────────────────┐
│  ScreenCaptureKit SCStream callback                         │
│  ─ delegate queue (non-RT worker)                           │
│  ─ ~5–20 ms cadence                                         │
│  ─ delivers CMSampleBuffer of system audio                  │
└────────────────────────┬────────────────────────────────────┘
                         │ convert CMSampleBuffer → interleaved Float32
                         │ resample if HW out rate ≠ source rate (rare;
                         │   both default to 48 kHz)
                         ▼
┌─────────────────────────────────────────────────────────────┐
│  CaptureRingBuffer.write(frames:count:)                     │
│  ─ producer side                                            │
│  ─ ~250–500 ms capacity (handles capture jitter)            │
└────────────────────────┬────────────────────────────────────┘
                         │ (lock-free SPSC handoff)
                         ▼
┌─────────────────────────────────────────────────────────────┐
│  AVAudioSourceNode render block                             │
│  ─ AUDIO RENDER THREAD                                      │
│  ─ called every 256–512 frames (~5–11 ms @ 48 kHz)          │
│  ─ drains CommandQueue (apply parameter changes)            │
│  ─ reads from CaptureRingBuffer                             │
│  ─ runs 5× Linkwitz-Riley 4-pole biquad cascade (vDSP)      │
│  ─ produces 5 mono float arrays                             │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│  Per-zone limiter + gain + mute (5 parallel chains)         │
│  ─ AUDIO RENDER THREAD                                      │
│  ─ peak limiter (look-ahead optional)                       │
│  ─ RMS limiter (profile-tied ceiling)                       │
│  ─ digital gain                                             │
│  ─ mute (zero out)                                          │
│  ─ writes RMS, peak, limiter-hit to MeterStore (atomic)     │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│  AVAudioMixerNode + auAudioUnit.channelMap                  │
│  ─ AUDIO RENDER THREAD                                      │
│  ─ routes mixer bus N → physical out N (1..5)               │
│  ─ buses 6..N silenced                                      │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│  Core Audio HAL → USB-C → MOTU UltraLite mk5 → amps → bed   │
└─────────────────────────────────────────────────────────────┘
```

**Latency budget at 48 kHz / 256-frame buffers:**
- ScreenCaptureKit capture: ~10 ms (variable, depends on source)
- Capture ring buffer fill: ~5–10 ms (smoothing)
- AVAudioEngine render: 5.3 ms (one buffer)
- HAL + USB out: ~5–10 ms (interface-dependent, MOTU low)
- **Total perceptual latency: ~25–40 ms** — inaudible / imperceptible for haptic use. (For comparison, lip-sync threshold is ~50 ms; pro DAW round-trip is typically 5–15 ms with no capture-bridge layer.)

### Path B: Meter Flow (Audio to UI)

```
[Render thread] writes MeterStore (atomic, every render block, ~200 Hz)
                         │
                         ▼
[CADisplayLink @ 60 Hz] reads MeterStore.snapshot()
                         │
                         ▼
[MeterPublisher] writes @Observable MeterViewModel
                         │
                         ▼
[SwiftUI views] re-render meter bars, octagon ring brightness, ceiling line
```

**Why CADisplayLink, not Combine `Timer.publish`:** CADisplayLink is synchronized to the screen refresh rate, so meter updates land exactly when the next frame is about to be drawn. Combine timers can drift and cause jank. CADisplayLink is the right tool whenever you're driving visual updates from a value that's changing faster than the display.

**Why not push from the audio thread:** Pushing into Combine from the render thread would (a) involve allocations and locks, (b) inject UI work into the audio thread's deadline budget, (c) cause priority inversion. The pull-from-snapshot pattern decouples completely.

### Path C: Command Flow (UI to Audio)

```
[Operator taps mute on zone 3]
            │
            ▼
[OperatorView.swift] calls sessionRunner.toggleZoneMute(zone: 3)
            │
            ▼
[SessionRunner.swift]
  - updates SessionState.zone3Muted = true (drives UI to redraw)
  - commandQueue.push(.setZoneMute(zone: 3, muted: true))
            │
            ▼ (lock-free SPSC)
[Render thread, top of next render block]
  - commandQueue.drain { case .setZoneMute(let z, let m): zoneChain.muted[z] = m }
  - applies before processing samples
            │
            ▼
[Next 256-frame buffer is silent on zone 3]
```

**End-to-end latency from tap to silence: ~5–15 ms.** Imperceptible to the operator.

### Path D: OSC Flow (Audio to Visualizer)

```
[OSCEmitter timer @ 60 Hz on a worker queue]
  - reads MeterStore.snapshot()
  - constructs OSCBundle:
      /zone/0/rms   <float>
      /zone/0/peak  <float>
      /zone/1/rms   <float>
      ...
      /fft/mag      <blob of 64 floats>
      /master/gain  <float>
      /profile      <int 0|1|2>
  - oscClient.send(bundle, to: "udp://localhost:9000")
```

**Why a separate process for the visualizer:** Three reasons. (1) The visualizer can crash/restart without taking down the audio engine — and vice versa. (2) The visualizer can be rewritten/replaced (Three.js → Metal → Unreal) without touching audio code. (3) The visualizer can run on a second display configured differently (e.g. dimmed brightness, no mouse cursor) without polluting the operator screen's settings.

### Path E: Persistence Flow (Preset Save/Load)

```
[Operator selects "Save preset…"] → modal asks for name
      │
      ▼
[SessionRunner.savePreset(name:)]
  - constructs Preset value type (profile, master gain, per-zone trims, arc choice, ...)
  - PresetStore.save(preset)
      │
      ▼
[PresetStore.save(_:)] (worker queue)
  - JSONEncoder().encode(preset)
  - Data.write(to: "~/Library/Application Support/SoundTemple/Presets/{name}.json", options: [.atomic])
  - on success: appendLog(.presetSaved(name))
```

Loading is the inverse, with one extra step: after decoding, the runner pushes `loadPreset(id:)` onto the CommandQueue, which the render thread interprets to apply gains/profile/mutes atomically (no sample-by-sample interpolation glitches).

---

## State Management

There are three kinds of state in the app, and they live in three different places:

| State Kind | Owner | Update Pattern | Subscribers |
|------------|-------|----------------|-------------|
| **Live audio meters** (RMS, peak, FFT, limiter hits) | `MeterStore` (audio realm) | Render thread writes atomically every render block (~200 Hz) | UI via `MeterPublisher` (60 Hz pull); OSC emitter (60 Hz pull); logger (low-rate pull on flag changes) |
| **Session state** (active preset, profile, master gain, zone trims, transport, timer, arc position) | `SessionState` (`@Observable` in UI realm, owned by SessionRunner) | UI mutates → SessionRunner pushes commands to audio + writes to PresetStore | OperatorView, ServiceMode, PresetStore (on save) |
| **Static config** (channel map, install-time per-channel trim, audio interface ID, kiosk PIN) | `ServiceConfig` (`@Observable` in service mode, persisted in JSON) | Mutated only in service mode | AudioEngine on launch + on service-mode commit |

**Critical rule:** The UI never reads from MeterStore directly. It always goes through MeterPublisher. This keeps the audio→UI direction one-way and rate-controlled. If a view wants live data, it subscribes to the publisher; if it just wants a snapshot (e.g. for screenshot/debug), it asks SessionRunner for a snapshot which gets it on the worker queue.

**Combine vs. AsyncStream vs. @Observable:**
- For the meter publisher → SwiftUI bridge: **`@Observable` macro.** The SwiftUI view binds to a single observable view-model that the CADisplayLink mutates 60 times per second. Modern, ergonomic, less boilerplate than Combine.
- For OSC emission: **plain timer + snapshot.** No need to put it on an `AsyncStream` because there's only one consumer (the OSC client) and it's not in SwiftUI.
- For limiter-hit notifications to the logger: **MeterStore atomic flag + worker poll.** Don't wire this through Combine — keep the audio-thread side trivially atomic.

---

## Threading Model

| Thread / Queue | Owner | Workload | Allowed APIs | Forbidden |
|----------------|-------|----------|--------------|-----------|
| **Main thread** | UI | SwiftUI rendering, gesture handling, modal flows, NSWindow ops | All UI APIs, `@Observable` reads/writes, `MeterPublisher.snapshot`, `SessionRunner` calls | Synchronous I/O, audio engine method calls during render |
| **Audio render thread** | AVAudioEngine (Core Audio) | Render block: drain commands, run DSP, write meters, fill output | C-style code only: pointers, scalars, pre-allocated buffers, `vDSP_*`, `memcpy`, atomics | Swift runtime calls, allocations, locks, file I/O, logging, Combine, ARC traffic on reference types, protocol dispatch through existentials |
| **SCStream delegate queue** | ScreenCaptureKit | Receive `CMSampleBuffer`, convert + write to capture ring | AVFoundation conversions, ring write | Audio engine calls (let the engine pull from the ring instead) |
| **OSC worker queue** | OSCEmitter | 60 Hz: snapshot meters, build OSC bundle, send UDP | OSCKit, Network.framework | Audio thread calls |
| **Persistence queue** (`DispatchQueue` "audio.soundtemple.persistence", serial) | PresetStore | JSON encode/decode, atomic file writes | Foundation file APIs | Audio thread calls |
| **Logger queue** (handled by swift-log file backend) | Logger | Drain log records, write to rolling files | swift-log, FileManager | Audio thread direct calls |
| **HAL listener queue** (Core Audio internal) | HALWatcher | Forward device-changed notifications | AudioObjectAddPropertyListener delegate | Audio thread direct calls (instead, push a Command to restart) |

**The cardinal rule: only the audio render thread is the audio render thread.** Everything else flows around it through the two bridges (MeterStore for outbound, CommandQueue for inbound).

---

## The Audio-Render-Thread → UI-Thread Bridge (The One That Matters Most)

This is the single most important contract in the project. Every glitch you'll ever debug starts with someone violating it.

### The bridge has exactly two channels:

#### Outbound (audio → UI/OSC/logger): `MeterStore`

- **Producer:** the AVAudioSourceNode/SinkNode render block, on the Core Audio render thread.
- **Consumers:** any thread, any number, any time.
- **Mechanism:** atomic loads/stores on POD primitives (`Float`, `UInt32`, `UInt64`) inside a pre-allocated flat struct.
- **Update rate (producer):** every render buffer (~200 Hz at 48 kHz / 256-frame buffers).
- **Update rate (consumers):** UI uses CADisplayLink at the screen refresh rate (60–120 Hz). OSC emitter uses a `DispatchSourceTimer` at 60 Hz. Logger uses a 5 Hz poll for flag-style events (limiter hits, underruns).
- **Why this is safe:** producers never wait on consumers; consumers may miss intermediate values but only the latest matters for meters; no cross-thread allocation; no priority inversion possible.
- **Implementation note:** for max safety on Apple silicon, use `Atomic<Float>` from Swift's `Synchronization` module (Swift 5.10+, requires macOS 14+). If pinning to an older Swift, use `_Atomic` C primitives wrapped in a Swift struct. Don't hand-roll using `volatile` casts in pure Swift — the language doesn't have `volatile` and the optimizer can reorder you.

#### Inbound (UI → audio): `CommandQueue`

- **Producer:** UI thread (or any non-audio thread; in practice, the SessionRunner is the gatekeeper).
- **Consumer:** the render thread, draining at the top of each render block.
- **Mechanism:** SPSC ring of `enum AudioCommand` (POD only — no captured closures, no reference types, no boxes). Atomic `UInt64` read/write indices.
- **Capacity:** 256 slots. If full, push returns false; SessionRunner retries on the next tick. In practice, queue depth never exceeds a handful because the render thread drains every ~5 ms.
- **Update rate (producer):** as fast as the operator can tap (effectively unbounded; realistic peak <100 Hz).
- **Update rate (consumer):** every render buffer (~200 Hz).
- **Why this is safe:** producer never blocks; consumer never allocates; commands are POD so there's no ARC traffic at the boundary; the render thread applies all queued commands before processing samples in the buffer, so a buffer is internally consistent.
- **Latency:** push-to-effect ≤ one render buffer (~5 ms). Imperceptible.

### What does NOT cross the bridge:

- Logging strings (audio thread sets a flag; the logger worker formats the message).
- File handles (audio thread never opens a file; capture sources own their own file/stream resources and feed the ring).
- Reference-type objects (no shared `class` instances on the audio thread side; the render block captures a `weak self` to one object — the AudioEngine itself — and that's it).
- Closures with captures (the render block is created once at engine setup; it doesn't re-allocate, doesn't capture new closures, doesn't call into anything that does).
- `print`, `os_log`, `Logger.log`, `String(format:)`, `Date()` calls (any of these from the render thread is a bug).

---

## Build Order (Dependency-Driven Phase Sketch)

This is for the roadmap. Each phase below maps to an obvious unit of value the team can ship and validate before the next phase depends on it. The dependency arrows are real — earlier phases unblock later ones.

### Phase 0 — Project Skeleton + Kiosk Shell (1 sprint)
- New Xcode project, folder structure as above
- Entitlements: `audio-input`, hardened runtime, NO sandbox
- KioskHost: full-screen NSWindow, presentation options, intercept Cmd-Q
- Empty SwiftUI OperatorView with placeholder octagon
- swift-log to file
- LaunchAgent + auto-login on a test Mac mini
- **Validates:** the box boots to the app and stays there. No audio yet.

### Phase 1 — Audio Output Path (test-tone to interface)  (1 sprint)
- AudioEngine + AudioGraph with a single `AVAudioSourceNode` emitting 1 kHz sine
- ChannelMapper sets `auAudioUnit.channelMap = [0,1,2,3,4]` to physical outputs 1..5
- 5 mono test signals (e.g. each output gets a different musical interval)
- CalibrationHarness UI: "click each ring, hear the corresponding zone"
- **Validates:** correct hardware wiring, channel map works, kiosk + audio interface co-exist.
- **Parallelizable with Phase 0** if audio hardware is on hand from day one.

### Phase 2 — Capture Source (file playback first, then ScreenCaptureKit) (2 sprints)
- CaptureSource protocol
- FileCaptureSource: read AVAudioFile, push frames into CaptureRingBuffer
- CaptureRingBuffer (lock-free SPSC ring)
- AudioGraph source node now drains the ring instead of generating sine
- ScreenCaptureKit source: SCStream + audio output type, CMSampleBuffer → AVAudioPCMBuffer → ring
- **Validates:** can play a file or capture Spotify and hear it on output 1 (still mono, no split yet).
- **Why file first:** lets us develop the ring buffer + source node + offline-render tests without the SCStream TCC prompt complicating CI.

### Phase 3 — Band Split + Per-Zone Channels (2 sprints)
- BandSplitProcessor: 4-pole Linkwitz-Riley crossovers via `vDSP_biquadm`, 4 crossover frequencies (90 / 220 / 700 / 2500 Hz from the prototype)
- ZoneChannel: per-zone gain + mute (no limiter yet)
- Wire band-split outputs to mixer buses 1..5
- Offline-render test: white noise in → assert each zone's spectral magnitude is what we expect
- **Validates:** the magic. Any captured song now distributes across zones.
- **Depends on:** Phase 2 (need a working capture).

### Phase 4 — MeterStore + UI Meters + Operator UI (2 sprints)
- MeterStore + per-zone RMS/peak from a sink node tap
- MeterPublisher + CADisplayLink
- OperatorView: octagon, channel strips with live meters, master fader, zone faders, mutes
- SessionState (`@Observable`) + SessionRunner
- CommandQueue end-to-end (master gain, zone gain, mute → audio)
- **Validates:** the operator can run a session at the lowest fidelity. Pick file, hit play, ride faders, see meters.
- **Depends on:** Phase 3 (need band-split outputs to meter).

### Phase 5 — Profiles + Limiters + Safety (1.5 sprints)
- Profile model (Sensitive / Standard / Intense) — gain ceilings per zone
- Per-zone peak + RMS limiter (vDSP-driven envelope follower + soft-knee compressor → brick wall)
- Profile picker UI in setup flow
- Visible ceiling line on meters
- Panic stop (1.5 s fade-to-silence command sequence)
- Contraindications card before session start
- **Validates:** the safety story. Cannot exceed profile ceiling. Panic stop works.
- **Depends on:** Phase 4 (need meters to draw the ceiling on).

### Phase 6 — Presets + Service Mode (1 sprint)
- Preset model (Codable)
- PresetStore (JSON in Application Support)
- Save / load / delete preset UI
- Service mode (PIN gesture → ChannelTrimEditor + InterfacePicker + LogViewer)
- Per-channel install-time trim (saved separately from operator presets)
- **Validates:** "Save Sensitive Seniors Evening" → restart app → load → same state.
- **Depends on:** Phase 4 (need session state to save).

### Phase 7 — OSC Emission + Visual Companion (1 sprint for OSC stub; visualizer separate)
- OSCEmitter (60 Hz timer, snapshot MeterStore, send `OSCBundle`)
- OSC schema (zone/N/rms, zone/N/peak, fft/mag, master/gain, profile)
- **The visualizer itself is a separate Xcode project** (or HTML/Three.js page) — out of this app's scope. SoundTemple emits; the visualizer subscribes.
- **Parallelizable with Phase 5/6** — once MeterStore is producing values (Phase 4), OSC can be built independently.

### Phase 8 — Hardening (1.5 sprints)
- HALWatcher (audio interface unplug/replug recovery)
- Audio engine watchdog (restart on render-thread fault)
- LaunchAgent KeepAlive
- Recovery test: `kill -9` 10×, `sudo reboot` 5×, verify boot-to-app within 30 s every time
- Fade-in/out on session start/end
- Logs reviewed for any audio-thread allocations (Instruments → Allocations + Time Profiler with audio-thread filter)
- **Validates:** can survive a real venue night.

### What can be parallelized

| Track A (one engineer) | Track B (second engineer / co-pilot) |
|------------------------|---------------------------------------|
| Phase 0 (kiosk shell, project skeleton) | (waits) |
| Phase 1 (audio out + channel map) | Phase 0 work continues — kiosk lockdown polish, LaunchAgent |
| Phase 2 (capture + ring buffer) | Phase 1 calibration UI (CalibrationHarness) |
| Phase 3 (band split + DSP) | OSC schema stub + visualizer scaffolding (Phase 7 prep) |
| Phase 4 (meters + operator UI) | Visualizer Three.js scene (Phase 7 work in parallel) |
| Phase 5 (limiter + safety) | Service mode UI + PresetStore (Phase 6 in parallel) |
| Phase 6 (presets) | Hardening tests (Phase 8 prep) |
| Phase 8 (hardening) | OSC emission integrated, visualizer connected end-to-end |

The critical-path is **Phase 0 → 1 → 2 → 3 → 4 → 5 → 8.** Phases 6, 7 can branch off Phase 4. Total critical-path ≈ 10 sprints / ~4–5 months for a single engineer; parallelizes down to ~3 months with a second engineer working on UI/visualizer.

---

## Scaling Considerations

This is a single-venue, single-room product. "Scaling" here is not user-count — it's *robustness over a multi-year permanent install* and *headroom for v2 features*.

| Dimension | At v1 launch (1 install) | At v1.x (1 install, mature) | At v2 (multi-feature, possibly multi-install) |
|-----------|--------------------------|-----------------------------|------------------------------------------------|
| **Audio channels** | 5 | 5 | 8–16 (some zones split into stereo or sub-zones) |
| **Capture sources** | System audio + file | + test-tone, + secondary mic for room measurement | + multiple simultaneous sources (background bed + foreground voice) |
| **DSP load** | 5× biquad cascade + limiters: ~3% of one M-series core | + FFT for visualizer, + silence detection: ~5% | + opportunistic stem-separation in background queue: 30–40% of one core (still fine) |
| **Preset count** | ~20 | ~50 | ~200; SwiftData becomes interesting; tags + search |
| **Visualizer scenes** | 1 | 1–2 | scene library; defer until validated |
| **Number of installs** | 1 (The School) | 1 | Possibly 3–5 venues; **then** consider preset cloud sync — never before |

### What breaks first (and how to fix)

1. **First bottleneck: ScreenCaptureKit changes between macOS revisions.** Apple has shipped breaking changes to SC audio every couple of macOS releases. Mitigation: pin macOS, and put SCStream behind the `CaptureSource` protocol so swapping in a fallback (BlackHole, AVAudioInputNode-based mic-of-the-loopback) is contained.
2. **Second bottleneck: Pro audio interface driver regression.** MOTU/RME ship driver updates that occasionally cause channel-map oddities. Mitigation: class-compliant mode is always our fallback; document the "switch to class-compliant" runbook in service mode.
3. **Third bottleneck: Swift runtime sneaking into the render thread.** Add a refactor and suddenly there's a `print` or a protocol cast inside the source node block. Mitigation: Instruments → Audio + Time Profiler audit before each ship, plus the `Audio/RealTime/` folder convention.
4. **Fourth bottleneck (only relevant at v2): stem separation as a real-time path.** htdemucs needs lookahead, which means we'd be playing audio that's 4 seconds behind real-time — broken for the captured-from-Spotify use case (operator alt-tabs, sees lag). v2 plan is correct: stems are a *background pre-process* for repeat songs, not an inline filter.

---

## Anti-Patterns

### Anti-Pattern 1: Calling Engine Methods From the UI Thread Inline

**What people do:** A SwiftUI button's action closure calls `audioEngine.mixerNode.outputVolume = 0.5` directly.

**Why it's wrong:** AVAudioEngine's APIs are *mostly* thread-safe but with sharp edges — node connections, format changes, and channel-map updates are explicitly NOT safe to do while the engine is running. Direct UI access tempts contributors to make this kind of change "just one little tweak" until something inexplicably crashes during a session.

**Do this instead:** All parameter changes go through `CommandQueue.push(...)`. The render thread applies them. The single-owner rule (Pattern 3) prevents anyone but `AudioEngine` from holding a reference to the engine instance.

---

### Anti-Pattern 2: Logging from the Render Thread

**What people do:** Add a `Logger.log("limiter hit on zone \(z) at \(rms) dB")` inside the render block "just for debugging."

**Why it's wrong:** `Logger.log` allocates strings, calls into `os_log` or file I/O, may take a lock. Any one of those will glitch the output. The "just for debugging" line ships to production because nobody removes it.

**Do this instead:** Set an atomic flag in `MeterStore`. A worker thread reads the flag at low rate (5 Hz is plenty) and produces the human-readable log line. Strict project lint: any reference to `Logger`, `print`, `os_log`, `NSLog` inside `Audio/RealTime/*.swift` fails CI.

---

### Anti-Pattern 3: Subscribing the UI Directly to a Combine Publisher Sourced From the Audio Thread

**What people do:** Wrap the render thread's per-buffer RMS calculation in a `PassthroughSubject<Float, Never>` and subscribe SwiftUI views to it. "Reactive!"

**Why it's wrong:** PassthroughSubject is allocating, locking, and ARC-trafficking. Calling `subject.send(value)` from inside the render block injects all of that into the audio deadline. Glitches guaranteed under load.

**Do this instead:** MeterStore (atomic flat struct) + CADisplayLink puller + `@Observable` view-model. The publisher pattern is right *between* the puller and the view — never crossing the audio thread.

---

### Anti-Pattern 4: Mixing Capture and Playback in One Node

**What people do:** Use `AVAudioInputNode` (which routes the system input device) and connect it directly to mixer/output. Or worse, configure the engine's input to be the same device as output for a "loopback."

**Why it's wrong:** AVAudioInputNode reads from the *current input device* — usually the Mac's mic, not the system audio mix. For system audio capture you need ScreenCaptureKit, and SCStream's CMSampleBuffer delivery is asynchronous on its own delegate queue, not in the engine's render context. Trying to bolt them together causes format mismatches, sample-rate drift, and undefined behavior.

**Do this instead:** Capture sources push frames into the CaptureRingBuffer on their own queue. The engine's source node *pulls* from the ring on the render thread. The ring is the buffer-and-clock-domain converter. This is the standard pattern for any "external producer + AVAudioEngine consumer" setup.

---

### Anti-Pattern 5: One Big God-Object Owning the Engine, the UI, and the Presets

**What people do:** Make a `SoundTempleController` singleton that holds the AVAudioEngine, the SCStream, the SwiftUI view model, the preset store. "Easy to access from anywhere."

**Why it's wrong:** Reconfiguration races (engine restart while UI is reading meters), test impossibility (can't fake any one part), and refactor-resistance (everything depends on everything).

**Do this instead:** One owner per resource (Pattern 3). Components communicate by method calls returning value types, plus the two bridges. SessionRunner is the orchestrator that holds references to the small set of owners it needs (AudioEngine for command-pushing, PresetStore for saving). Views talk to SessionRunner, not to anything else.

---

### Anti-Pattern 6: Running the Visualizer In-Process

**What people do:** Add a `MetalKit` view to the operator UI that does the FFT visualization, "to keep everything in one app."

**Why it's wrong:** GPU work, even on Metal, can hit driver hangs that block the main run loop. A visualizer crash or hiccup must not affect audio. Also: the visualizer needs to run on a *different display*, often with a totally different aesthetic (full-screen, no chrome, dimmed cursor) — bolting that into the operator app duplicates window management code.

**Do this instead:** Visualizer is a separate process. SoundTemple emits OSC. The visualizer (Three.js in a chromeless web view, or a tiny SwiftUI MetalKit app) subscribes. They live and die independently.

---

### Anti-Pattern 7: Per-Sample Parameter Smoothing in Pure Swift

**What people do:** When master gain changes from 0.5 → 0.6, ramp it sample-by-sample over the next 256 frames in Swift: `for i in 0..<frameCount { gain = lerp(...); buffer[i] *= gain }`.

**Why it's wrong:** Per-sample Swift loops with arithmetic in the body don't autovectorize cleanly; you can blow your CPU budget on a 5-channel mix. Also the ramp logic accumulates state that needs re-allocation handling on parameter changes.

**Do this instead:** Use `vDSP_vrampmul` (vector ramp + multiply, SIMD-accelerated) for parameter ramps. Pre-allocate the ramp scratch buffer. Standard pro-audio idiom.

---

### Anti-Pattern 8: Skipping the Offline-Render Test Suite

**What people do:** "We test the audio in the room before each release."

**Why it's wrong:** A hardware-dependent test loop is slow, non-reproducible, and turns "did the limiter regress" into a 2-hour bring-up. Bugs slip in.

**Do this instead:** AVAudioEngine offline manual rendering mode + Swift Testing. Drive a known input file through the graph, capture the 5-channel output, assert spectral magnitudes / limiter behavior / channel routing. Runs in CI in seconds. Hardware test becomes a smoke check, not a regression suite.

---

## Integration Points

### External Services / Frameworks

| Service | Integration Pattern | Notes |
|---------|---------------------|-------|
| **ScreenCaptureKit** | Owned by `ScreenCaptureSource`; runs on the SC-provided delegate queue; converts `CMSampleBuffer` → frames → CaptureRingBuffer write. TCC permission requested on first launch (one-time prompt; survives reboot). | Pin macOS to 14.4+ or 15.1+ to dodge known SC audio bugs. Implement reconnect on stream-stopped events. |
| **Core Audio HAL** | Reached through `engine.outputNode.auAudioUnit.channelMap` for our 5-channel routing. HALWatcher subscribes to `kAudioHardwarePropertyDevices` for device-changed events. | If the chosen interface disappears, fall back to the default device with a warning banner — don't crash. |
| **Pro audio interface (MOTU/RME)** | USB Audio Class 2 device. macOS sees it natively (with vendor driver giving better latency/loopback features). User picks the interface in service mode by friendly name. | Class-compliant fallback is always the safety net. |
| **Visualizer process** | OSC over UDP to `localhost:9000` (configurable). Bundle of per-zone meters + FFT + master state at 60 Hz. | One-way only — visualizer never sends commands back to audio. |

### Internal Boundaries (the contracts we promise to keep)

| Boundary | Communication | Notes |
|----------|---------------|-------|
| **CaptureSource ↔ AudioEngine** | One direction only: capture writes to `CaptureRingBuffer`; the engine's source node reads from it on the render thread. No method calls between them. | The ring is the formal interface. Any new capture source just implements `CaptureSource` and writes frames. |
| **AudioGraph ↔ everywhere else** | One direction outbound: writes `MeterStore`. One direction inbound: drains `CommandQueue`. No other surface. | The render thread cannot be reached except through these two. |
| **SessionRunner ↔ AudioEngine** | SessionRunner pushes to CommandQueue. SessionRunner never holds a direct reference to engine internals. | Lets us mock CommandQueue in tests for SessionRunner unit tests. |
| **OperatorView ↔ everything** | Reads from `SessionState` (`@Observable`) + `MeterPublisher`. Writes through `SessionRunner` method calls only. | Views don't push commands. Views don't read MeterStore. |
| **PresetStore ↔ filesystem** | All writes are atomic (`Data.write(... .atomic)`). All reads tolerate corrupt files (decode error → log + skip). | Hand-editability is a feature; preserve it. |
| **OSCEmitter ↔ MeterStore** | Polling read at 60 Hz. OSCEmitter has zero coupling to AudioEngine. | If OSCEmitter slows, audio keeps running unaffected. |

---

## Sources

- [Apple — AVAudioEngine documentation](https://developer.apple.com/documentation/avfaudio/avaudioengine) — node-graph contract, render-thread safety — **HIGH**
- [Apple — AVAudioSourceNode documentation](https://developer.apple.com/documentation/avfaudio/avaudiosourcenode) — render-block real-time constraints — **HIGH**
- [Apple — AVAudioSinkNode documentation](https://developer.apple.com/documentation/avfaudio/avaudiosinknode) — real-time tap pattern (the right primitive for level metering) — **HIGH**
- [Apple — Manual rendering mode (`enableManualRenderingMode`)](https://developer.apple.com/documentation/avfaudio/avaudioengine/2881251-enablemanualrenderingmode) — offline-render testing path — **HIGH**
- [Apple — vDSP biquad cascade (`vDSP_biquadm`)](https://developer.apple.com/documentation/accelerate/vdsp/discrete-cosine-transforms/applying-biquadratic-filters) — multi-channel biquad pattern for the band split — **HIGH**
- [Apple — ScreenCaptureKit audio capture](https://developer.apple.com/documentation/screencapturekit/) — SCStream + capturesAudio + CMSampleBuffer delivery — **HIGH**
- [Apple — Synchronization (Atomic) in Swift 5.10](https://developer.apple.com/documentation/synchronization/atomic) — modern atomic primitives (preferred over hand-rolled C atomics in v1) — **HIGH**
- [Apple — Avoid Heap Allocations on the Audio Thread (WWDC 2017 — Mastering Audio Workshop)](https://developer.apple.com/videos/play/wwdc2017/501/) — canonical Apple guidance for Core Audio realtime — **HIGH**
- [Tasty Pixel — Four common mistakes in audio development](https://atastypixel.com/four-common-mistakes-in-audio-development/) — gold standard real-time audio thread rules; author of TPCircularBuffer — **HIGH**
- [Tasty Pixel — TPCircularBuffer](https://github.com/michaeltyson/TPCircularBuffer) — reference SPSC ring-buffer implementation; can be wrapped from Swift — **HIGH**
- [orjpap blog — AVAudioSourceNode/SinkNode Low-Level Audio In Swift](https://orjpap.github.io/swift/real-time/audio/avfoundation/2020/06/19/avaudiosourcenode.html) — practical Swift example confirming the render-block pattern used in this document — **MEDIUM** (older but still consistent with current Apple docs)
- [orjpap blog — AVAudioEffectNode: low-level audio effects in Swift (2024)](https://orjpap.github.io/swift/low-level/audio/avfoundation/2024/09/19/avAudioEffectNode.html) — recent confirmation of the patterns — **MEDIUM**
- [GitHub — CastorLogic/SignalKit](https://github.com/CastorLogic/SignalKit) — exemplar Swift project demonstrating no-alloc, no-lock, no-runtime-call DSP processors usable from `AVAudioSourceNode` and IOProc callbacks; includes a lock-free ring buffer — **HIGH**
- [Swift Forums — Real-time audio DSP in pure Swift, no C++ needed](https://forums.swift.org/t/real-time-audio-dsp-in-pure-swift-no-c-needed/85101) — community discussion confirming Swift can be used in real-time audio if discipline is maintained — **MEDIUM**
- [Apple Developer Forums — AVAudioEngine and Multiroute](https://developer.apple.com/forums/thread/15416) — confirmed `auAudioUnit.channelMap` pattern for >2 channel routing — **MEDIUM**
- [Apple Developer Forums — VU meter AUAudioUnit](https://developer.apple.com/forums/thread/39193) — confirmed AVAudioSinkNode tap as the right primitive for metering — **MEDIUM**
- [Apple — CADisplayLink documentation](https://developer.apple.com/documentation/quartzcore/cadisplaylink) — the right clock for syncing UI updates to display refresh — **HIGH**
- [Apple — `@Observable` macro / Observation framework](https://developer.apple.com/documentation/observation) — modern SwiftUI state-binding mechanism used in the MeterPublisher → view-model bridge — **HIGH**
- [GitHub — orchetect/OSCKit](https://github.com/orchetect/OSCKit) — Swift OSC client used for the visualizer bridge; consistent with STACK.md choice — **HIGH**
- [Yamaha ProVisionaire Touch Kiosk — operator-lockdown design](https://usa.yamaha.com/products/proaudio/software/provisionaire/index.html) — kiosk-pattern reference informing the OperatorView/ServiceMode split — **MEDIUM**

---

*Architecture research for: SoundTemple — permanent macOS-native multi-channel haptic sound-bed installation.*
*Researched: 2026-04-25*
