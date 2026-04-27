# SoundTemple

A macOS spatial audio controller for a custom 5-zone haptic speaker — the octagonal sound bed at The School (Greenpoint, Brooklyn).

Pick any source (a local file, or system audio from Spotify/YouTube/etc.), and SoundTemple splits it into 5 frequency bands and routes them to the 5 zones of the bed (head, heart, belly, root, feet) via any multi-output Core Audio interface.

Think Sonos's controller app, or Dolby Atmos Renderer, but for a one-off custom speaker.

## Quick start

```bash
cd ~/SoundTemple

# Build & run as a Swift Package executable
swift build
swift run SoundTemple

# Run unit tests (verifies the band splitter)
swift test
```

The first time you select "System Audio" as a source, macOS will prompt for **Screen Recording** permission. Grant it in *System Settings → Privacy & Security → Screen Recording*, then restart the app.

## How it works

```
┌─────────────────┐    ┌──────────────┐    ┌────────────────┐    ┌──────────────┐
│ CaptureSource   │ →  │ RingBuffer   │ →  │ BandSplitter   │ →  │ 5x ZoneChan  │
│ • file          │    │ (lock-free)  │    │ (4x LR4 xover) │    │ gain · mute  │
│ • system audio  │    │              │    │                │    │ trim · ø     │
│ • test tone     │    │              │    │                │    │              │
└─────────────────┘    └──────────────┘    └────────────────┘    └──────┬───────┘
                                                                       │
                            ┌──────────────────────────────────────────┘
                            ▼
                   ┌────────────────────┐    ┌──────────────────────┐
                   │ Core Audio HAL     │ →  │ Multi-out interface  │
                   │ channelMap [0..4]  │    │ MOTU/RME/Focusrite   │
                   └────────────────────┘    └──────────────────────┘

   UI thread ──► CommandQueue (lock-free SPSC) ──► render thread
   render thread ──► MeterStore (lock-free flat struct) ──► UI thread
```

The audio render thread is sacred — code in `SoundTemple/Audio/RealTime/` runs there and follows strict no-allocation, no-lock, no-Swift-runtime rules. See `SoundTemple/Audio/RealTime/README.md`.

## Crossover frequencies

Default 4th-order Linkwitz-Riley crossovers (configurable per scene):

| Crossover | Frequency | Lower zone | Upper zone |
|-----------|-----------|------------|------------|
| 1 | 90 Hz | Feet | Root |
| 2 | 220 Hz | Root | Belly |
| 3 | 700 Hz | Belly | Heart |
| 4 | 2,500 Hz | Heart | Head |

Sub-bass (<90 Hz) → **Feet** (the central transducer)
Highs (>2.5 kHz) → **Head** (outer ring transducers)

## Project layout

```
SoundTemple/
├── App/                  SwiftUI app entry, AppState
├── Audio/
│   ├── RealTime/         Lock-free primitives (MeterStore, CommandQueue, RingBuffer)
│   ├── Sources/          File / SystemAudio / TestTone capture sources
│   ├── DSP/              Biquad, BandSplitter, ZoneChannel
│   └── Output/           AudioEngine + Core Audio device enumeration
├── UI/                   SwiftUI views (octagon visualizer, channel strips)
├── Scenes/               (planned: scene save/recall — Phase 3)
└── Persistence/          (planned: scene JSON storage — Phase 3)

SoundTempleTests/         XCTest unit tests
prototype-v1.html         Original Web Audio prototype — visual design contract
.planning/                GSD project planning artifacts
```

## Phase status

- ✅ **Phase 1: Audio Engine** — capture sources, band split, multi-channel output, lock-free metering
- ◆ **Phase 2: Operator UI** — octagon visualizer + channel strips (current minimum UI in `ContentView.swift`; design contract is `prototype-v1.html`)
- ⬜ **Phase 3: Scenes & Calibration** — save/recall named scenes

See `.planning/ROADMAP.md` for full detail.

## Hardware

The app is hardware-agnostic — it talks to whatever multi-output Core Audio interface is plugged in. Tested target: **MOTU UltraLite mk5** (USB-C, 18-in/22-out). Any class-compliant interface with ≥5 outputs works.

For software-only validation (no audio interface), you can create an **Aggregate Device** in *Audio MIDI Setup* combining the built-in output multiple times to get ≥5 channels, or use a virtual loopback like BlackHole.
